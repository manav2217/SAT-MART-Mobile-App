import 'package:flutter/material.dart';

class ItemImage extends StatelessWidget {
  final String? url;
  final double size;
  const ItemImage(this.url, {super.key, this.size = 96});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: size,
      height: size,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.shopping_basket_outlined,
          size: size * 0.4, color: scheme.outline),
    );
    if (url == null || url!.isEmpty) return placeholder;
    return Image.network(
      url!,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => placeholder,
    );
  }
}
