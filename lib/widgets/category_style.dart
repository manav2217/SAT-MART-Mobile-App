import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

/// Icon + soft colour for a category circle, picked from its name so new
/// Turnover Center groups get a sensible look automatically.
class CategoryStyle {
  final IconData icon;
  final Color background;
  final Color foreground;
  const CategoryStyle(this.icon, this.background, this.foreground);

  static const _mint = (Color(0xFFD1FAE5), SatColors.evergreen);
  static const _gold = (Color(0xFFFFEDD5), Color(0xFF9A5B00));
  static const _teal = (Color(0xFFCCFBF1), SatColors.teal);

  static CategoryStyle of(ProductCategory c, int index) {
    final n = c.name.toLowerCase();
    final icon = switch (n) {
      _
          when n.contains('kirana') ||
              n.contains('staple') ||
              n.contains('grain') =>
        Icons.rice_bowl_outlined,
      _ when n.contains('oil') || n.contains('ghee') =>
        Icons.water_drop_outlined,
      _ when n.contains('snack') || n.contains('biscuit') =>
        Icons.cookie_outlined,
      _
          when n.contains('beverage') ||
              n.contains('tea') ||
              n.contains('drink') =>
        Icons.local_cafe_outlined,
      _
          when n.contains('dairy') ||
              n.contains('bakery') ||
              n.contains('milk') =>
        Icons.bakery_dining_outlined,
      _ when n.contains('cosmetic') || n.contains('beauty') =>
        Icons.face_retouching_natural_outlined,
      _ when n.contains('personal') || n.contains('care') => Icons.spa_outlined,
      _ when n.contains('clean') || n.contains('home') =>
        Icons.cleaning_services_outlined,
      _ => Icons.storefront_outlined,
    };
    final colors = [_mint, _gold, _teal][index % 3];
    return CategoryStyle(icon, colors.$1, colors.$2);
  }
}

/// Round category button with its name underneath (Home strip & Categories grid).
class CategoryCircle extends StatelessWidget {
  final ProductCategory category;
  final int index;
  final VoidCallback onTap;
  final double size;
  const CategoryCircle(
      {super.key,
      required this.category,
      required this.index,
      required this.onTap,
      this.size = 60});

  @override
  Widget build(BuildContext context) {
    final s = CategoryStyle.of(category, index);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: size + 18,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size,
              height: size,
              decoration:
                  BoxDecoration(color: s.background, shape: BoxShape.circle),
              child: Icon(s.icon, color: s.foreground, size: size * 0.45),
            ),
            const SizedBox(height: 6),
            Text(category.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(height: 1.25)),
          ],
        ),
      ),
    );
  }
}
