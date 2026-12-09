import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../screens/item_detail_screen.dart';
import 'add_button.dart';
import 'item_image.dart';

/// "% OFF" pill in turmeric with evergreen text.
class OfferBadge extends StatelessWidget {
  final int percent;
  const OfferBadge(this.percent, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: const ShapeDecoration(
            color: SatColors.turmeric, shape: StadiumBorder()),
        child: Text('$percent% OFF', style: SatText.badge),
      );
}

/// Price in evergreen with the MRP struck through underneath.
class PriceBlock extends StatelessWidget {
  final Item item;
  final TextStyle style;
  const PriceBlock(this.item, {super.key, this.style = SatText.price});

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Never wrap a price ("₹28 / 9"); shrink slightly on narrow cards instead.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(rupees(item.pricePaise), style: style, maxLines: 1),
          ),
          if (item.mrpPaise > item.pricePaise)
            Text(rupees(item.mrpPaise), style: SatText.mrp, maxLines: 1),
        ],
      );
}

/// Product tile: square photo with offer badge, 2-line name, pack size,
/// price + MRP and the ADD/stepper button (Kirana Modern product card).
class ItemCard extends StatelessWidget {
  final Item item;

  /// Show the brand (e.g. "Aashirvaad") above the name, as on search results.
  final bool showBrand;
  const ItemCard(this.item, {super.key, this.showBrand = false});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final faded = !item.inStock;
    return Card(
      color: faded ? const Color(0xFFFBFBFC) : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => ItemDetailScreen(item))),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Opacity(
                      opacity: faded ? 0.5 : 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: ColoredBox(
                          color: const Color(0xFFF2F4F6),
                          child: LayoutBuilder(
                            builder: (_, c) =>
                                ItemImage(item.imageUrl, size: c.maxWidth),
                          ),
                        ),
                      ),
                    ),
                    if (item.discountPercent > 0 && !faded)
                      Positioned(
                          top: 8,
                          left: 8,
                          child: OfferBadge(item.discountPercent)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (showBrand)
                Text(item.brand ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelMedium?.copyWith(color: SatColors.teal)),
              // Two lines reserved so prices and buttons line up across a row.
              SizedBox(
                height: 40,
                child: Text(item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleSmall?.copyWith(height: 1.4)),
              ),
              const SizedBox(height: 2),
              Text(item.unit ?? '', style: t.bodySmall),
              const Spacer(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: PriceBlock(item)),
                  AddButton(item),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 2-column grid of product cards (more columns on wide screens).
class ItemGrid extends StatelessWidget {
  final List<Item> items;
  final bool shrinkWrap;
  final ScrollController? controller;
  final EdgeInsets padding;
  final bool showBrand;
  const ItemGrid(this.items,
      {super.key,
      this.shrinkWrap = false,
      this.controller,
      this.padding = const EdgeInsets.all(16),
      this.showBrand = false});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      controller: controller,
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: padding,
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 230,
        mainAxisExtent: showBrand ? 336 : 318,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) => ItemCard(items[i], showBrand: showBrand),
    );
  }
}
