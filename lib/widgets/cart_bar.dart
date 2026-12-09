import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';
import '../store.dart';
import '../screens/cart_screen.dart';

/// Floating evergreen pill: "2 items · ₹558" + turmeric "View Cart" button.
class CartBar extends StatelessWidget {
  const CartBar({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    if (cart.isEmpty) return const SizedBox.shrink();
    // Live free-delivery progress from the store's settings.
    final settings = context.watch<StoreState>().settings;
    final threshold =
        settings.deliveryEnabled ? settings.freeDeliveryAbovePaise : null;
    final String? deliveryHint = threshold == null
        ? null
        : cart.subtotalPaise >= threshold
            ? 'Free delivery unlocked ✓'
            : 'Add ${rupees(threshold - cart.subtotalPaise)} more for free delivery';
    void open() => Navigator.push(
        context, MaterialPageRoute(builder: (_) => const CartScreen()));
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: Material(
          color: SatColors.evergreen,
          shape: const StadiumBorder(),
          elevation: 3,
          shadowColor: SatColors.evergreen.withValues(alpha: 0.35),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: open,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
              child: Row(
                children: [
                  const Icon(Icons.shopping_bag_outlined,
                      color: Colors.white, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${cart.count} item${cart.count == 1 ? '' : 's'} · ${rupees(cart.subtotalPaise)}',
                          style: const TextStyle(
                              fontFamily: SatFonts.body,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white),
                        ),
                        if (deliveryHint != null)
                          Text(deliveryHint,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontFamily: SatFonts.body,
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.8))),
                      ],
                    ),
                  ),
                  Material(
                    color: SatColors.turmeric,
                    shape: const StadiumBorder(),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: open,
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        child: Text('View Cart',
                            style: TextStyle(
                                fontFamily: SatFonts.body,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: SatColors.evergreen)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
