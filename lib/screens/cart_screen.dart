import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';
import '../store.dart';
import '../widgets/add_button.dart';
import '../widgets/bill_summary.dart';
import '../widgets/item_image.dart';
import 'checkout_screen.dart';
import 'item_list_screen.dart';
import 'login_screen.dart';

/// Cart (Stitch "6. Cart", Kirana Modern): free-delivery progress, item cards,
/// savings band, bill summary and a pinned "Proceed to checkout" button.
class CartScreen extends StatelessWidget {
  /// True when shown as a bottom-nav tab (no back button).
  final bool embedded;
  const CartScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    final s = context.watch<StoreState>().settings;
    final t = Theme.of(context).textTheme;

    if (cart.isEmpty) {
      return Scaffold(
        appBar: AppBar(
            title: const Text('My cart'), automaticallyImplyLeading: !embedded),
        body: _EmptyCart(embedded: embedded),
      );
    }

    final belowMin = cart.subtotalPaise < s.minOrderPaise;
    final opens = s.opensLater();
    final threshold = s.deliveryEnabled ? s.freeDeliveryAbovePaise : null;
    final fee = s.deliveryEnabled ? s.deliveryFeeFor(cart.subtotalPaise) : null;

    return Scaffold(
      appBar: AppBar(
        title:
            Text('My cart (${cart.count} item${cart.count == 1 ? '' : 's'})'),
        automaticallyImplyLeading: !embedded,
        actions: [
          TextButton(
              onPressed: () => _confirmClear(context, cart),
              child: const Text('Clear'))
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (threshold != null) ...[
            _FreeDeliveryProgress(
                subtotal: cart.subtotalPaise, threshold: threshold),
            const SizedBox(height: 12),
          ],
          for (final line in cart.lines) ...[
            _CartLineCard(line: line),
            const SizedBox(height: 10),
          ],
          if (cart.savingsPaise > 0) ...[
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                  color: const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                const Icon(Icons.savings_outlined, color: SatColors.evergreen),
                const SizedBox(width: 10),
                Text('You save ${rupees(cart.savingsPaise)}',
                    style: t.titleSmall?.copyWith(color: SatColors.evergreen)),
                const Spacer(),
                Text('vs. MRP',
                    style: t.bodySmall?.copyWith(color: SatColors.evergreen)),
              ]),
            ),
            const SizedBox(height: 12),
          ],
          BillSummary(
            itemTotal: cart.subtotalPaise,
            deliveryFee: fee,
            toPay: cart.subtotalPaise + (fee ?? 0),
          ),
          if (s.pickupEnabled && fee != null && fee > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 4),
              child: Text(
                  'No delivery fee if you choose store pickup at checkout.',
                  style: t.bodySmall),
            ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        above: !s.isOpen
            ? const _Warning('The store is not taking orders right now.')
            : belowMin
                ? _Warning('Minimum order is ${rupees(s.minOrderPaise)}. '
                    'Add ${rupees(s.minOrderPaise - cart.subtotalPaise)} more.')
                : opens != null
                    ? _Warning('The shop opens at ${formatOpening(opens)}. '
                        'Your order will be handled then.')
                    : null,
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: belowMin || !s.isOpen
                ? null
                : () async {
                    if (!await LoginScreen.ensureSignedIn(context)) return;
                    if (!context.mounted) return;
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const CheckoutScreen()));
                  },
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Proceed to checkout'),
                SizedBox(width: 8),
                Icon(Icons.arrow_forward, size: 20)
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context, Cart cart) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove all items?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Keep')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Clear cart')),
        ],
      ),
    );
    if (ok == true) cart.clear();
  }
}

class _FreeDeliveryProgress extends StatelessWidget {
  final int subtotal;
  final int threshold;
  const _FreeDeliveryProgress(
      {required this.subtotal, required this.threshold});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final unlocked = subtotal >= threshold;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
          color: const Color(0xFFD1FAE5),
          borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(unlocked ? Icons.check_circle : Icons.local_shipping_outlined,
                color: SatColors.evergreen),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                unlocked
                    ? 'You get free home delivery!'
                    : 'Add ${rupees(threshold - subtotal)} more for free home delivery',
                style: t.titleSmall?.copyWith(color: SatColors.evergreen),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: (subtotal / threshold).clamp(0, 1).toDouble(),
              minHeight: 8,
              color: SatColors.evergreen,
              backgroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _CartLineCard extends StatelessWidget {
  final CartLine line;
  const _CartLineCard({required this.line});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final item = line.item;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: ColoredBox(
                  color: const Color(0xFFF2F4F6),
                  child: ItemImage(item.imageUrl, size: 72)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall),
                  if ((item.unit ?? '').isNotEmpty)
                    Text(item.unit!, style: t.bodySmall),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(rupees(line.totalPaise),
                                style: SatText.price.copyWith(fontSize: 18)),
                            if (line.qty > 1)
                              Text('${line.qty} × ${rupees(item.pricePaise)}',
                                  style: t.bodySmall)
                            else if (item.mrpPaise > item.pricePaise)
                              Text(rupees(item.mrpPaise), style: SatText.mrp),
                          ],
                        ),
                      ),
                      AddButton(item, height: 38),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  final String text;
  const _Warning(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Icon(Icons.info_outline,
              size: 18, color: Theme.of(context).colorScheme.error),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.error)),
          ),
        ]),
      );
}

class _EmptyCart extends StatelessWidget {
  final bool embedded;
  const _EmptyCart({required this.embedded});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 44,
              backgroundColor: Color(0xFFD1FAE5),
              child: Icon(Icons.shopping_basket_outlined,
                  size: 40, color: SatColors.evergreen),
            ),
            const SizedBox(height: 18),
            Text('Your cart is empty', style: t.titleLarge),
            const SizedBox(height: 6),
            Text('Add atta, oil, snacks, cosmetics and more from the shop.',
                textAlign: TextAlign.center,
                style: t.bodyMedium?.copyWith(color: SatColors.muted)),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                if (embedded) {
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const ItemListScreen(
                              title: 'Best Offers', featuredOnly: true)));
                } else {
                  Navigator.pop(context);
                }
              },
              child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('Start shopping')),
            ),
          ],
        ),
      ),
    );
  }
}
