import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';
import '../services/order_service.dart';
import '../services/payment_service.dart';
import '../store.dart';
import '../widgets/bill_summary.dart';
import 'address_form_screen.dart';
import 'order_detail_screen.dart';

/// Checkout (Stitch "8. Checkout", Kirana Modern): delivery/pickup toggle,
/// address card, payment radio cards, note, mint bill summary, pinned button.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  late String _fulfillment;
  late String _payment;
  List<Address> _addresses = [];
  String? _addressId;
  final _notes = TextEditingController();
  bool _loadingAddresses = true;
  bool _placing = false;
  String? _orderKey;

  @override
  void initState() {
    super.initState();
    final s = context.read<StoreState>().settings;
    _fulfillment = s.deliveryEnabled ? 'delivery' : 'pickup';
    _payment = s.onlinePaymentEnabled ? 'online' : 'cod';
    _loadAddresses();
  }

  Future<void> _loadAddresses({String? select}) async {
    try {
      final list = await OrderService.addresses();
      if (!mounted) return;
      setState(() {
        _addresses = list;
        _addressId = select ??
            _addressId ??
            (list.isEmpty
                ? null
                : list
                    .firstWhere((a) => a.isDefault, orElse: () => list.first)
                    .id);
        _loadingAddresses = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loadingAddresses = false);
    }
  }

  Future<void> _addAddress() async {
    final saved = await Navigator.push<Address>(
        context, MaterialPageRoute(builder: (_) => const AddressFormScreen()));
    if (saved != null) await _loadAddresses(select: saved.id);
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _placeOrder() async {
    final cart = context.read<Cart>();
    final settings = context.read<StoreState>().settings;
    if (_fulfillment == 'delivery' && _addressId == null) {
      _toast('Please add a delivery address');
      return;
    }
    setState(() => _placing = true);
    // Kept across a retry after a lost connection, so the retry finds the
    // order already made instead of making a second one.
    final orderKey = _orderKey ??= OrderService.newOrderKey();
    try {
      final placed = await OrderService.createOrder(
        orderKey: orderKey,
        items: cart.toOrderPayload(),
        fulfillment: _fulfillment,
        paymentMethod: _payment,
        expectedTotalPaise: _totalPaise(cart, settings),
        addressId: _fulfillment == 'delivery' ? _addressId : null,
        notes: _notes.text,
      );

      // An order exists now: the next attempt, if any, is a new order.
      _orderKey = null;

      if (placed.razorpay != null) {
        final result = await PaymentService.pay(
          razorpay: placed.razorpay!,
          storeName: settings.storeName,
          description: 'Order #${placed.orderNo}',
        );
        if (!result.success) {
          // Free up the unpaid order; the cart stays so the customer can retry.
          await OrderService.cancel(placed.id)
              .catchError((Object e) => logError(e, null, 'cancel unpaid'));
          _toast(result.error ?? 'Payment was not completed');
          return;
        }
        try {
          await OrderService.verifyPayment(
            orderId: placed.id,
            razorpayOrderId:
                result.orderId ?? placed.razorpay!['order_id'] as String,
            paymentId: result.paymentId!,
            signature: result.signature!,
          );
        } catch (e, st) {
          // Payment went through at Razorpay; the webhook will confirm it.
          logError(e, st, 'verifyPayment');
        }
      }

      cart.clear();
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                OrderDetailScreen(orderId: placed.id, justPlaced: true)),
      );
    } catch (e, st) {
      // The API answered "no" (out of stock, store closed): nothing was made,
      // and what the customer sends next will differ. Only an unanswered
      // request keeps its key.
      if (!isNetworkError(e)) _orderKey = null;
      if (_pricesChanged(e)) {
        // Show the new prices and total; the customer places the order again.
        logError(e, st, 'placeOrder');
        try {
          await cart.refresh(CatalogApi.itemsByIds);
          _toast('Prices have changed. Please check the new total '
              'and place your order again.');
        } catch (_) {
          _toast('Prices have changed. Please go back to your cart '
              'and check it before ordering.');
        }
        return;
      }
      _toast(friendlyError(e, stack: st, where: 'placeOrder'));
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  /// What the customer is shown, in paise: the total the order must match.
  int _totalPaise(Cart cart, StoreSettings s) =>
      cart.subtotalPaise +
      (_fulfillment == 'delivery' ? s.deliveryFeeFor(cart.subtotalPaise) : 0);

  static bool _pricesChanged(Object e) {
    final api = e is DioException ? ApiException.from(e) : null;
    return api?.code == 'order.price_changed';
  }

  Future<void> _pickAddress() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text('Deliver to', style: Theme.of(c).textTheme.titleLarge),
              const SizedBox(height: 8),
              RadioGroupList(
                addresses: _addresses,
                selectedId: _addressId,
                onChanged: (id) => Navigator.pop(c, id),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(c, '__new__'),
                icon: const Icon(Icons.add),
                label: const Text('Add new address'),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == '__new__') {
      await _addAddress();
    } else if (picked != null) {
      setState(() => _addressId = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    final s = context.watch<StoreState>().settings;
    final t = Theme.of(context).textTheme;
    final delivery = _fulfillment == 'delivery';
    final fee = delivery ? s.deliveryFeeFor(cart.subtotalPaise) : 0;
    final total = _totalPaise(cart, s);
    final address = _addresses.where((a) => a.id == _addressId).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          _FulfillmentToggle(
            value: _fulfillment,
            deliveryEnabled: s.deliveryEnabled,
            pickupEnabled: s.pickupEnabled,
            onChanged: (v) => setState(() => _fulfillment = v),
          ),
          const SizedBox(height: 20),
          Text(delivery ? 'Deliver to' : 'Pick up from', style: t.titleMedium),
          const SizedBox(height: 8),
          if (!delivery)
            _InfoCard(
              icon: Icons.storefront_outlined,
              title: s.storeName,
              subtitle:
                  s.address ?? 'We will notify you when your order is ready.',
            )
          else if (_loadingAddresses)
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(24),
                    child: LinearProgressIndicator()))
          else if (address == null)
            _InfoCard(
              icon: Icons.add_location_alt_outlined,
              title: 'No saved address yet',
              subtitle: 'Add one to get your order delivered.',
              action: 'Add',
              onAction: _addAddress,
            )
          else
            _InfoCard(
              icon: Icons.home_outlined,
              title: '${address.label} · ${address.recipientName}',
              subtitle: '${address.oneLine}\n${address.phone}',
              action: 'Change',
              onAction: _pickAddress,
            ),
          const SizedBox(height: 20),
          Text('Payment method', style: t.titleMedium),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: _payment,
            onChanged: (v) => setState(() => _payment = v ?? _payment),
            child: Column(
              children: [
                if (s.onlinePaymentEnabled)
                  _PaymentCard(
                    value: 'online',
                    selected: _payment == 'online',
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'Pay online',
                    subtitle: 'UPI, cards, netbanking',
                    onTap: () => setState(() => _payment = 'online'),
                  ),
                if (s.onlinePaymentEnabled && s.codEnabled)
                  const SizedBox(height: 10),
                if (s.codEnabled)
                  _PaymentCard(
                    value: 'cod',
                    selected: _payment == 'cod',
                    icon: delivery
                        ? Icons.payments_outlined
                        : Icons.storefront_outlined,
                    title: delivery ? 'Cash / UPI on delivery' : 'Pay at store',
                    subtitle: delivery
                        ? 'Pay when your order arrives'
                        : 'Pay when you collect your order',
                    onTap: () => setState(() => _payment = 'cod'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _notes,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'Add a note for your order (optional)',
              prefixIcon: Padding(
                padding: EdgeInsets.only(left: 12, right: 8, bottom: 20),
                child: Icon(Icons.edit_note, color: SatColors.muted),
              ),
              prefixIconConstraints: BoxConstraints(),
              contentPadding: EdgeInsets.all(14),
            ),
          ),
          const SizedBox(height: 20),
          BillSummary(
            itemTotal: cart.subtotalPaise,
            deliveryFee: delivery ? fee : null,
            toPay: total,
            mint: true,
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _placing ? null : _placeOrder,
            child: _placing
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(_payment == 'online'
                    ? 'Pay ${rupees(total)}'
                    : 'Place order · ${rupees(total)}'),
          ),
        ),
      ),
    );
  }
}

/// Grey rounded track with an evergreen pill on the selected option.
class _FulfillmentToggle extends StatelessWidget {
  final String value;
  final bool deliveryEnabled, pickupEnabled;
  final ValueChanged<String> onChanged;
  const _FulfillmentToggle(
      {required this.value,
      required this.deliveryEnabled,
      required this.pickupEnabled,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget seg(String v, String label, IconData icon, bool enabled) {
      final sel = value == v;
      final fg =
          sel ? Colors.white : (enabled ? SatColors.ink : SatColors.faint);
      return Expanded(
        child: Semantics(
          button: true,
          selected: sel,
          enabled: enabled,
          child: GestureDetector(
            onTap: enabled && !sel ? () => onChanged(v) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 44,
              decoration: ShapeDecoration(
                  color: sel ? SatColors.evergreen : Colors.transparent,
                  shape: const StadiumBorder()),
              child:
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 19, color: fg),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(
                        fontFamily: SatFonts.body,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: fg)),
              ]),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: const ShapeDecoration(
          color: Color(0xFFECEEF0), shape: StadiumBorder()),
      child: Row(children: [
        seg('delivery', 'Home delivery', Icons.delivery_dining_outlined,
            deliveryEnabled),
        seg('pickup', 'Store pickup', Icons.storefront_outlined, pickupEnabled),
      ]),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final String? action;
  final VoidCallback? onAction;
  const _InfoCard(
      {required this.icon,
      required this.title,
      required this.subtitle,
      this.action,
      this.onAction});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
                radius: 22,
                backgroundColor: const Color(0xFFD1FAE5),
                child: Icon(icon, color: SatColors.evergreen)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.titleSmall),
                    const SizedBox(height: 2),
                    Text(subtitle, style: t.bodySmall?.copyWith(height: 1.4)),
                  ]),
            ),
            if (action != null)
              TextButton(onPressed: onAction, child: Text(action!)),
          ],
        ),
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  final String value;
  final bool selected;
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const _PaymentCard(
      {required this.value,
      required this.selected,
      required this.icon,
      required this.title,
      required this.subtitle,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Material(
      color: selected ? SatColors.mint : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
            color: selected ? SatColors.evergreen : SatColors.line,
            width: selected ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(children: [
            CircleAvatar(
              radius: 20,
              backgroundColor:
                  selected ? const Color(0xFFD1FAE5) : const Color(0xFFF2F4F6),
              child: Icon(icon,
                  size: 20,
                  color: selected ? SatColors.evergreen : SatColors.muted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.titleSmall),
                    Text(subtitle, style: t.bodySmall),
                  ]),
            ),
            Radio<String>(value: value, activeColor: SatColors.evergreen),
          ]),
        ),
      ),
    );
  }
}

class RadioGroupList extends StatelessWidget {
  final List<Address> addresses;
  final String? selectedId;
  final ValueChanged<String?> onChanged;
  const RadioGroupList(
      {super.key,
      required this.addresses,
      required this.selectedId,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return RadioGroup<String>(
      groupValue: selectedId,
      onChanged: onChanged,
      child: Column(
        children: [
          for (final a in addresses)
            RadioListTile<String>(
              value: a.id!,
              contentPadding: EdgeInsets.zero,
              title: Text('${a.label} · ${a.recipientName}'),
              subtitle: Text('${a.oneLine}\n${a.phone}'),
              isThreeLine: true,
            ),
        ],
      ),
    );
  }
}
