import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';

/// Evergreen "ADD" pill that turns into a − qty + stepper once the item is in
/// the cart (Kirana Modern design). Out-of-stock items show a grey label.
class AddButton extends StatelessWidget {
  final Item item;
  final double height;
  const AddButton(this.item, {super.key, this.height = 40});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    final qty = cart.qtyOf(item.id);

    if (!item.inStock) {
      return Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: const ShapeDecoration(
            color: Color(0xFFF2F4F6), shape: StadiumBorder()),
        child: Text('Out of stock',
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: SatColors.faint)),
      );
    }

    void add() {
      if (!cart.add(item)) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
              content: Text('Only ${formatQty(item.stock)} available')));
      }
    }

    const label = TextStyle(
        fontFamily: SatFonts.body,
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: Colors.white);

    if (qty == 0) {
      return SizedBox(
        height: height,
        child: Material(
          color: SatColors.evergreen,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: add,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Center(child: Text('ADD', style: label)),
            ),
          ),
        ),
      );
    }

    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: const ShapeDecoration(
          color: SatColors.evergreen, shape: StadiumBorder()),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepIcon(Icons.remove, 'Remove one', () => cart.remove(item)),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 20),
            child: Text('$qty', textAlign: TextAlign.center, style: label),
          ),
          _StepIcon(Icons.add, 'Add one', add),
        ],
      ),
    );
  }
}

class _StepIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _StepIcon(this.icon, this.tooltip, this.onTap);

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tooltip,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Icon(icon, size: 17, color: Colors.white),
          ),
        ),
      );
}
