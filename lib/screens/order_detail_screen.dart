import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../store.dart';
import '../widgets/bill_summary.dart';
import '../widgets/status_views.dart';
import '../services/order_service.dart';
import 'orders_screen.dart';

class OrderDetailScreen extends StatefulWidget {
  final String orderId;
  final bool justPlaced;
  const OrderDetailScreen(
      {super.key, required this.orderId, this.justPlaced = false});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  Order? _order;
  Object? _error;
  int? _seenVersion;
  Timer? _live;

  @override
  void initState() {
    super.initState();
    _fetch();
    // Status changes made by the store show up without a pull-to-refresh.
    // An order that has ended does not change again, so asking stops.
    _live = Timer.periodic(orderRefreshEvery, (_) {
      final status = _order?.status;
      if (status == OrderStatus.completed || status == OrderStatus.cancelled) {
        _live?.cancel();
      } else {
        _fetch(quiet: true);
      }
    });
  }

  @override
  void dispose() {
    _live?.cancel();
    super.dispose();
  }

  /// Loads the order with its items. Used on open, pull-to-refresh and the timer.
  Future<void> _fetch({bool quiet = false}) async {
    try {
      final o = await OrderService.orderWithItems(widget.orderId);
      if (mounted) {
        setState(() {
          _order = o;
          _error = null;
        });
      }
    } catch (e) {
      // A background refresh that fails leaves the order on screen as it is.
      if (quiet && _order != null) return;
      if (mounted) {
        setState(() => _error = e);
        reportIfOffline(context, e);
      }
    }
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel this order?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('No')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Yes, cancel')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await OrderService.cancel(widget.orderId);
      await _fetch();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  static const _deliverySteps = [
    OrderStatus.placed,
    OrderStatus.confirmed,
    OrderStatus.packed,
    OrderStatus.outForDelivery,
    OrderStatus.completed,
  ];
  static const _pickupSteps = [
    OrderStatus.placed,
    OrderStatus.confirmed,
    OrderStatus.packed,
    OrderStatus.readyForPickup,
    OrderStatus.completed,
  ];

  @override
  Widget build(BuildContext context) {
    // Back online after a failed load: fetch again without waiting for a tap.
    final version = context.watch<StoreState>().catalogVersion;
    if (_seenVersion != null && version != _seenVersion && _error != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
    }
    _seenVersion = version;
    final settings = context.watch<StoreState>().settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Order details')),
      body: Builder(
        builder: (context) {
          final o = _order;
          if (o == null && _error != null) {
            return ErrorRetry(error: _error!, onRetry: _fetch);
          }
          if (o == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final t = Theme.of(context).textTheme;
          final steps = o.isDelivery ? _deliverySteps : _pickupSteps;
          final canCancel = !o.isPaid &&
              (o.status == OrderStatus.placed ||
                  o.status == OrderStatus.pendingPayment);
          const gap = SizedBox(height: 12);

          return RefreshIndicator(
            onRefresh: _fetch,
            child: ListView(
              // Pull-to-refresh must work even when the order fits on one screen.
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (widget.justPlaced && o.status != OrderStatus.cancelled) ...[
                  const _PlacedBanner(),
                  gap,
                ],
                // Order number + status
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('ORDER NUMBER',
                                  style: t.labelSmall?.copyWith(
                                      color: SatColors.muted,
                                      letterSpacing: 0.8)),
                              const SizedBox(height: 2),
                              Text(o.displayNo, style: t.headlineSmall),
                              Text(formatDateTime(o.createdAt),
                                  style: t.bodySmall),
                            ],
                          ),
                        ),
                        StatusChip(o.status, delivery: o.isDelivery),
                      ],
                    ),
                  ),
                ),
                gap,
                if (o.status == OrderStatus.cancelled)
                  const _Notice(
                    icon: Icons.cancel_outlined,
                    text:
                        'This order was cancelled. If you paid online, please visit the store to get your money back.',
                    background: Color(0xFFFEE2E2),
                    color: Color(0xFFB91C1C),
                  )
                else if (o.status == OrderStatus.pendingPayment)
                  const _Notice(
                    icon: Icons.hourglass_top,
                    text:
                        'Waiting for your payment to be confirmed. This usually takes a few seconds.',
                    background: Color(0xFFFFEDD5),
                    color: Color(0xFF9A5B00),
                  )
                else
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Order progress', style: t.titleMedium),
                          const SizedBox(height: 14),
                          _Timeline(
                              steps: steps,
                              current: steps.indexOf(o.status),
                              delivery: o.isDelivery),
                        ],
                      ),
                    ),
                  ),
                gap,
                // Items
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Text('Items in order', style: t.titleMedium),
                          const Spacer(),
                          Text(
                              '${o.lines.length} item${o.lines.length == 1 ? '' : 's'}',
                              style: t.bodySmall),
                        ]),
                        const SizedBox(height: 10),
                        for (final l in o.lines)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                                color: const Color(0xFFF6F7F9),
                                borderRadius: BorderRadius.circular(12)),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      color: const Color(0xFFD1FAE5),
                                      borderRadius: BorderRadius.circular(10)),
                                  child: Text('${formatQty(l.qty)}×',
                                      style: t.titleSmall?.copyWith(
                                          color: SatColors.evergreen)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(l.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: t.titleSmall),
                                      Text(
                                          [
                                            if ((l.unit ?? '').isNotEmpty)
                                              l.unit!,
                                            '${formatQty(l.qty)} × ${rupees(l.pricePaise)}',
                                          ].join(' · '),
                                          style: t.bodySmall),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(rupees(l.lineTotalPaise),
                                    style: t.titleSmall),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                gap,
                BillSummary(
                  // A full order always has both; without them (never
                  // expected) only the total is shown, not made-up parts.
                  itemTotal: o.subtotalPaise ?? o.totalPaise,
                  deliveryFee: o.isDelivery ? o.deliveryFeePaise : null,
                  toPay: o.totalPaise,
                  toPayLabel: o.isPaid ? 'Total paid' : 'Total to pay',
                  mint: true,
                ),
                gap,
                // Payment + address
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
                    child: Column(
                      children: [
                        _InfoRow(
                          icon: Icons.account_balance_wallet_outlined,
                          label: 'PAYMENT',
                          value: o.paymentLabel,
                          trailing: o.isPaid
                              ? const _Pill('Paid', Color(0xFFD1FAE5),
                                  SatColors.evergreen)
                              : o.paymentMethod == 'cod'
                                  ? const _Pill('Pay later', Color(0xFFF2F4F6),
                                      SatColors.muted)
                                  : null,
                        ),
                        const Divider(),
                        if (o.address != null)
                          _InfoRow(
                            icon: Icons.location_on_outlined,
                            label: 'DELIVERY ADDRESS',
                            value:
                                '${o.address!.label} · ${o.address!.recipientName}, ${o.address!.phone}\n'
                                '${o.address!.oneLine}',
                          )
                        else
                          _InfoRow(
                            icon: Icons.storefront_outlined,
                            label: 'PICK UP FROM',
                            value: [
                              settings.storeName,
                              if ((settings.address ?? '').isNotEmpty)
                                settings.address!
                            ].join('\n'),
                          ),
                        if ((o.notes ?? '').isNotEmpty) ...[
                          const Divider(),
                          _InfoRow(
                              icon: Icons.edit_note,
                              label: 'YOUR NOTE',
                              value: o.notes!),
                        ],
                      ],
                    ),
                  ),
                ),
                if (canCancel) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton.icon(
                      onPressed: _cancel,
                      style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFB91C1C)),
                      icon: const Icon(Icons.close),
                      label: const Text('Cancel order'),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PlacedBanner extends StatelessWidget {
  const _PlacedBanner();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: const Color(0xFFD1FAE5),
          borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        const CircleAvatar(
          radius: 26,
          backgroundColor: SatColors.evergreen,
          child: Icon(Icons.check, color: Colors.white, size: 28),
        ),
        const SizedBox(width: 14),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Order placed!',
                style: t.headlineSmall?.copyWith(color: SatColors.evergreen)),
            Text("We'll notify you as your order moves along.",
                style: t.bodyMedium?.copyWith(color: SatColors.evergreen)),
          ]),
        ),
      ]),
    );
  }
}

/// Vertical progress: done steps are evergreen with a tick, the current one is
/// highlighted with a short explanation, later ones are grey.
class _Timeline extends StatelessWidget {
  final List<OrderStatus> steps;
  final int current;
  final bool delivery;
  const _Timeline(
      {required this.steps, required this.current, required this.delivery});

  static IconData _icon(OrderStatus s, bool delivery) => switch (s) {
        OrderStatus.placed => Icons.receipt_long_outlined,
        OrderStatus.confirmed => Icons.inventory_2_outlined,
        OrderStatus.packed => Icons.shopping_bag_outlined,
        OrderStatus.outForDelivery => Icons.local_shipping_outlined,
        OrderStatus.readyForPickup => Icons.storefront_outlined,
        _ => delivery ? Icons.home_outlined : Icons.done_all,
      };

  static String _title(OrderStatus s, bool delivery) =>
      s == OrderStatus.completed
          ? (delivery ? 'Delivered' : 'Picked up')
          : s.label;

  static String _hint(OrderStatus s, bool delivery) => switch (s) {
        OrderStatus.placed => 'We have received your order',
        OrderStatus.confirmed => 'The store has accepted your order',
        OrderStatus.packed => 'Your items are packed',
        OrderStatus.outForDelivery => 'Your order is on the way',
        OrderStatus.readyForPickup => 'Come to the store to collect it',
        _ => delivery
            ? 'Delivered. Thank you for shopping!'
            : 'Collected. Thank you for shopping!',
      };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 36,
                  child: Column(children: [
                    _dot(i),
                    if (i < steps.length - 1)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          color: i < current
                              ? SatColors.evergreen
                              : SatColors.line,
                        ),
                      ),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 7, bottom: 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _title(steps[i], delivery),
                          style: t.titleSmall?.copyWith(
                            color: i <= current
                                ? SatColors.evergreen
                                : SatColors.muted,
                            fontWeight: i == current
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                        if (i == current)
                          Text(_hint(steps[i], delivery), style: t.bodySmall),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _dot(int i) {
    final done =
        i < current || (i == current && steps[i] == OrderStatus.completed);
    final now = i == current;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done || now ? SatColors.evergreen : const Color(0xFFF2F4F6),
        boxShadow: now && !done
            ? [
                BoxShadow(
                    color: SatColors.evergreen.withValues(alpha: 0.25),
                    blurRadius: 0,
                    spreadRadius: 4)
              ]
            : null,
      ),
      child: Icon(done ? Icons.check : _icon(steps[i], delivery),
          size: 18, color: done || now ? Colors.white : SatColors.muted),
    );
  }
}

class _Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color background, color;
  const _Notice(
      {required this.icon,
      required this.text,
      required this.background,
      required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: background, borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontFamily: SatFonts.body,
                      color: color,
                      fontWeight: FontWeight.w600,
                      height: 1.4))),
        ]),
      );
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Widget? trailing;
  const _InfoRow(
      {required this.icon,
      required this.label,
      required this.value,
      this.trailing});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
            radius: 20,
            backgroundColor: const Color(0xFFF2F4F6),
            child: Icon(icon, size: 20, color: SatColors.evergreen)),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: t.labelSmall
                    ?.copyWith(color: SatColors.muted, letterSpacing: 0.8)),
            const SizedBox(height: 2),
            Text(value, style: t.bodyMedium?.copyWith(height: 1.4)),
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final Color background, color;
  const _Pill(this.text, this.background, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration:
            ShapeDecoration(color: background, shape: const StadiumBorder()),
        child: Text(text,
            style: TextStyle(
                fontFamily: SatFonts.body,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color)),
      );
}
