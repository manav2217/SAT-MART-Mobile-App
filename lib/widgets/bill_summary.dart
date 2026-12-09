import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

/// "Bill summary" card used on Cart and Checkout (Kirana Modern).
class BillSummary extends StatelessWidget {
  /// In paise, as everywhere in the app.
  final int itemTotal;

  /// null = don't show a delivery row (e.g. store pickup).
  final int? deliveryFee;
  final int toPay;
  final String toPayLabel;
  final bool mint;
  const BillSummary({
    super.key,
    required this.itemTotal,
    required this.deliveryFee,
    required this.toPay,
    this.toPayLabel = 'To pay',
    this.mint = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget row(String a, String b, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Text(a, style: t.bodyMedium?.copyWith(color: SatColors.muted)),
            const Spacer(),
            Text(b,
                style: t.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color ?? SatColors.ink)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: mint ? SatColors.mint : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: mint ? SatColors.mintBorder : SatColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Bill summary', style: t.titleMedium),
          const SizedBox(height: 8),
          row('Item total', rupees(itemTotal)),
          if (deliveryFee != null)
            row('Delivery fee',
                deliveryFee == 0 ? 'FREE' : rupees(deliveryFee!),
                color: deliveryFee == 0 ? SatColors.sprout : null),
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 8), child: Divider()),
          Row(children: [
            Text(toPayLabel, style: t.titleMedium),
            const Spacer(),
            Text(rupees(toPay), style: SatText.priceHero),
          ]),
        ],
      ),
    );
  }
}

/// Full-width pinned primary button with a top divider (Cart, Checkout).
class BottomActionBar extends StatelessWidget {
  final Widget child;
  final Widget? above;
  const BottomActionBar({super.key, required this.child, this.above});

  @override
  Widget build(BuildContext context) => Container(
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
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [if (above != null) above!, child]),
          ),
        ),
      );
}
