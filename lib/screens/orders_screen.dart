import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';
import '../store.dart';
import '../widgets/status_views.dart';
import '../services/order_service.dart';
import 'cart_screen.dart';
import 'item_list_screen.dart';
import 'login_screen.dart';
import 'order_detail_screen.dart';

/// My orders (Stitch "11. My Orders", Kirana Modern): filter chips and order
/// cards with status, total and a quick action (View / Reorder).
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My orders')),
      body: StreamBuilder(
        stream: supa.auth.onAuthStateChange,
        builder: (context, _) {
          if (supa.auth.currentUser == null) {
            return _EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Sign in to see your orders',
              subtitle: 'Track deliveries and reorder your usual items.',
              button: 'Sign in',
              onPressed: () => LoginScreen.ensureSignedIn(context),
            );
          }
          return const _OrderList();
        },
      ),
    );
  }
}

enum _Filter {
  all('All'),
  active('Active'),
  done('Completed'),
  cancelled('Cancelled');

  const _Filter(this.label);
  final String label;

  bool matches(Order o) => switch (this) {
        _Filter.all => true,
        _Filter.active =>
          o.status.isOpen || o.status == OrderStatus.pendingPayment,
        _Filter.done => o.status == OrderStatus.completed,
        _Filter.cancelled => o.status == OrderStatus.cancelled,
      };
}

class _OrderList extends StatefulWidget {
  const _OrderList();

  @override
  State<_OrderList> createState() => _OrderListState();
}

class _OrderListState extends State<_OrderList> {
  // Live stream: status changes from the store show up without refreshing.
  var _stream = OrderService.myOrders();
  int? _seenVersion;
  bool _hadError = false;
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    // Back online after an error: reconnect the live feed by itself.
    final version = context.watch<StoreState>().catalogVersion;
    if (_seenVersion != null && version != _seenVersion && _hadError) {
      _hadError = false;
      _stream = OrderService.myOrders();
    }
    _seenVersion = version;
    return StreamBuilder<List<Order>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          _hadError = true;
          WidgetsBinding.instance.addPostFrameCallback(
              (_) => reportIfOffline(context, snap.error!));
          return ErrorRetry(
            error: snap.error!,
            onRetry: () => setState(() => _stream = OrderService.myOrders()),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snap.data!;
        if (all.isEmpty) {
          return _EmptyState(
            icon: Icons.shopping_basket_outlined,
            title: 'No orders yet',
            subtitle:
                'Atta, oil, snacks, cosmetics: your first order is a few taps away.',
            button: 'Start shopping',
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const ItemListScreen(
                        title: 'Best Offers', featuredOnly: true))),
          );
        }
        final orders = all.where(_filter.matches).toList();
        return RefreshIndicator(
          // Reconnects the live feed (e.g. after the phone was offline).
          onRefresh: () async =>
              setState(() => _stream = OrderService.myOrders()),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final f in _Filter.values) ...[
                    _FilterChip(
                      label: f.label,
                      count:
                          f == _Filter.all ? null : all.where(f.matches).length,
                      selected: _filter == f,
                      onTap: () => setState(() => _filter = f),
                    ),
                    const SizedBox(width: 8),
                  ],
                ]),
              ),
              const SizedBox(height: 14),
              if (orders.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Text('No ${_filter.label.toLowerCase()} orders',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium),
                )
              else
                for (final o in orders) ...[
                  OrderCard(order: o),
                  const SizedBox(height: 12),
                ],
            ],
          ),
        );
      },
    );
  }
}

/// One order in the list.
class OrderCard extends StatelessWidget {
  final Order order;
  const OrderCard({super.key, required this.order});

  void _open(BuildContext context) => Navigator.push(context,
      MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: order.id)));

  static String _when(DateTime d) {
    final local = d.toLocal();
    final today = DateUtils.dateOnly(DateTime.now());
    final day = DateUtils.dateOnly(local);
    if (day == today) return 'Today';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return formatShortDate(local);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final o = order;
    final cancelled = o.status == OrderStatus.cancelled;
    final finished = cancelled || o.status == OrderStatus.completed;
    final (label, icon) = switch (o.status) {
      _ when finished => ('Reorder', Icons.replay),
      OrderStatus.outForDelivery => ('Track', Icons.local_shipping_outlined),
      OrderStatus.readyForPickup => ('Pickup info', Icons.storefront_outlined),
      _ => ('Track', Icons.timeline),
    };
    final highlight = o.status == OrderStatus.outForDelivery ||
        o.status == OrderStatus.readyForPickup;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: o.displayNo, style: t.titleLarge),
                      TextSpan(
                          text: '  ·  ${_when(o.createdAt)}',
                          style: t.bodySmall),
                    ])),
                  ),
                  StatusChip(o.status, delivery: o.isDelivery),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                  '${o.isDelivery ? 'Delivery' : 'Store pickup'}  ·  ${o.paymentLabel}',
                  style: t.bodySmall),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(rupees(o.totalPaise),
                      style: SatText.price.copyWith(
                        fontSize: 22,
                        color:
                            cancelled ? SatColors.faint : SatColors.evergreen,
                        decoration:
                            cancelled ? TextDecoration.lineThrough : null,
                        decorationColor: SatColors.faint,
                      )),
                  const Spacer(),
                  if (highlight)
                    FilledButton.icon(
                      onPressed: () => _open(context),
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 42)),
                      icon: Icon(icon, size: 18),
                      label: Text(label),
                    )
                  else
                    TextButton.icon(
                      onPressed: finished
                          ? () => reorder(context, o)
                          : () => _open(context),
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0xFFF2F4F6),
                        foregroundColor: SatColors.evergreen,
                        shape: const StadiumBorder(),
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      icon: Icon(icon, size: 18),
                      label: Text(label),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Adds the items of a past order to the cart again, at today's price and
/// within today's stock. Tells the customer what could not be added.
Future<void> reorder(BuildContext context, Order o) async {
  final messenger = ScaffoldMessenger.of(context);
  final cart = context.read<Cart>();
  try {
    final full = o.lines.isEmpty ? await OrderService.orderWithItems(o.id) : o;
    final ids = [
      for (final l in full.lines)
        if (l.itemId != null) l.itemId!
    ];
    final items = {for (final i in await CatalogApi.itemsByIds(ids)) i.id: i};
    var added = 0, missing = 0;
    for (final l in full.lines) {
      final item = l.itemId == null ? null : items[l.itemId];
      if (item == null || !item.inStock) {
        missing++;
        continue;
      }
      var any = false;
      for (var n = 0; n < l.qty.round(); n++) {
        if (!cart.add(item)) break;
        any = true;
      }
      any ? added++ : missing++;
    }
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(added == 0
          ? 'Sorry, these items are not available right now.'
          : 'Added $added item${added == 1 ? '' : 's'} to your cart'
              '${missing > 0 ? ' ($missing not available)' : ''}'),
      action: added == 0 || !context.mounted
          ? null
          : SnackBarAction(
              label: 'View cart',
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const CartScreen())),
            ),
    ));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip(
      {required this.label,
      required this.count,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : SatColors.ink;
    return Material(
      color: selected ? SatColors.evergreen : Colors.white,
      shape: StadiumBorder(
          side: BorderSide(
              color: selected ? SatColors.evergreen : SatColors.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Text(
            count == null || count == 0 ? label : '$label ($count)',
            style: TextStyle(
                fontFamily: SatFonts.body,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: fg),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, subtitle, button;
  final VoidCallback onPressed;
  const _EmptyState(
      {required this.icon,
      required this.title,
      required this.subtitle,
      required this.button,
      required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(
              radius: 44,
              backgroundColor: const Color(0xFFD1FAE5),
              child: Icon(icon, size: 40, color: SatColors.evergreen)),
          const SizedBox(height: 18),
          Text(title, style: t.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: t.bodyMedium?.copyWith(color: SatColors.muted)),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: onPressed,
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(button)),
          ),
        ]),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  final OrderStatus status;
  final bool? delivery;
  const StatusChip(this.status, {super.key, this.delivery});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      OrderStatus.cancelled => (
          const Color(0xFFFEE2E2),
          const Color(0xFFB91C1C)
        ),
      OrderStatus.completed => (const Color(0xFFF2F4F6), SatColors.muted),
      OrderStatus.pendingPayment => (
          const Color(0xFFFFEDD5),
          const Color(0xFF9A5B00)
        ),
      _ => (const Color(0xFFD1FAE5), SatColors.evergreen),
    };
    final label = status == OrderStatus.completed && delivery != null
        ? (delivery! ? 'Delivered' : 'Picked up')
        : status.label;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: ShapeDecoration(color: bg, shape: const StadiumBorder()),
      child: Text(label,
          style: TextStyle(
              fontFamily: SatFonts.body,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg)),
    );
  }
}
