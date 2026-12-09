import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';
import '../widgets/add_button.dart';
import '../widgets/item_card.dart';
import '../widgets/item_image.dart';
import 'cart_screen.dart';

/// Product details (Stitch "5. Product Details", Kirana Modern): photo card
/// with offer badge, info card (brand, pack size, name, price, stock warning,
/// description) and a sticky bottom bar with the total and ADD/stepper.
class ItemDetailScreen extends StatelessWidget {
  final Item item;
  const ItemDetailScreen(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final qty = context.watch<Cart>().qtyOf(item.id);
    final lowStock = item.inStock && item.stock <= 5;

    return Scaffold(
      appBar: AppBar(
        title: Text(item.categoryName ?? '', overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Cart',
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const CartScreen())),
            icon: Badge(
              isLabelVisible: context.watch<Cart>().count > 0,
              label: Text('${context.watch<Cart>().count}'),
              backgroundColor: SatColors.turmeric,
              textColor: SatColors.evergreen,
              child: const Icon(Icons.shopping_cart_outlined),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // Photo card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: AspectRatio(
                aspectRatio: 1.15,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Opacity(
                      opacity: item.inStock ? 1 : 0.5,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: LayoutBuilder(
                            builder: (_, c) =>
                                ItemImage(item.imageUrl, size: c.maxWidth)),
                      ),
                    ),
                    if (item.discountPercent > 0)
                      Positioned(
                          top: 0,
                          left: 0,
                          child: OfferBadge(item.discountPercent)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Info card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text((item.brand ?? '').toUpperCase(),
                            style: t.labelMedium?.copyWith(
                                color: SatColors.teal, letterSpacing: 0.8)),
                      ),
                      if ((item.unit ?? '').isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: const ShapeDecoration(
                              color: Color(0xFFF2F4F6), shape: StadiumBorder()),
                          child: Text(item.unit!,
                              style: t.labelMedium
                                  ?.copyWith(color: SatColors.muted)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(item.name, style: t.headlineSmall),
                  const SizedBox(height: 12),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      Text(rupees(item.pricePaise), style: SatText.priceHero),
                      if (item.mrpPaise > item.pricePaise)
                        Text(rupees(item.mrpPaise),
                            style: SatText.mrp.copyWith(fontSize: 15)),
                      if (item.discountPercent > 0)
                        OfferBadge(item.discountPercent),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('Inclusive of all taxes', style: t.bodySmall),
                  if (!item.inStock) ...[
                    const SizedBox(height: 12),
                    const _StockChip(
                        icon: Icons.remove_shopping_cart_outlined,
                        text: 'Out of stock',
                        color: Color(0xFFF2F4F6)),
                  ] else if (lowStock) ...[
                    const SizedBox(height: 12),
                    _StockChip(
                        icon: Icons.local_fire_department_outlined,
                        text: 'Only ${formatQty(item.stock)} left',
                        color: const Color(0xFFFFEDD5)),
                  ],
                  if (item.description?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 16),
                    Text(item.description!,
                        style: t.bodyLarge?.copyWith(height: 1.5)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(top: BorderSide(color: SatColors.line)),
          boxShadow: [
            BoxShadow(
                color: SatColors.evergreen.withValues(alpha: 0.06),
                blurRadius: 16,
                offset: const Offset(0, -4))
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(qty > 1 ? 'Total for $qty' : 'Total price',
                          style: t.bodySmall),
                      Text(rupees(item.pricePaise * (qty == 0 ? 1 : qty)),
                          style: SatText.priceHero),
                    ],
                  ),
                ),
                AddButton(item, height: 48),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StockChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _StockChip(
      {required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(10)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: SatColors.ink),
            const SizedBox(width: 6),
            Text(text,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(color: SatColors.ink)),
          ],
        ),
      );
}
