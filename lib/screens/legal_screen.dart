import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../store.dart';

enum LegalDoc { terms, privacy }

/// In-app Terms and Privacy Policy.
///
/// DRAFT wording: the shop owner should review it (and have it checked if
/// needed) before the app goes on the Play Store. The Play Store also needs
/// the privacy policy at a public URL.
class LegalScreen extends StatelessWidget {
  final LegalDoc doc;
  const LegalScreen(this.doc, {super.key});

  static const _updated = '5 December 2026';

  @override
  Widget build(BuildContext context) {
    final s = context.watch<StoreState>().settings;
    final store = s.storeName;
    final contact = [
      if ((s.phone ?? '').isNotEmpty) 'phone ${s.phone}',
      if ((s.address ?? '').isNotEmpty) 'or visit us at ${s.address}',
    ].join(' ');
    final contactLine = contact.isEmpty ? 'contact the store.' : '$contact.';

    final sections = doc == LegalDoc.terms
        ? <(String, String)>[
            (
              'About us',
              '$store is a kirana, cosmetics and general store run by Shree Ashapura Traders. '
                  'This app lets you order from our shop for home delivery or store pickup.'
            ),
            (
              'Your account',
              'You sign in with your mobile number and a one-time code. Keep your phone secure; '
                  'orders placed from your account are treated as placed by you.'
            ),
            (
              'Prices and stock',
              'Prices, offers and stock are taken from our shop billing system and can change. '
                  'If an item becomes unavailable after you order, we will tell you and adjust the order. Refunds for online payments are given at the store.'
            ),
            (
              'Orders',
              'An order is confirmed when the store accepts it. We may cancel an order if items are '
                  'out of stock, the address is outside our delivery area, or the order looks wrong.'
            ),
            (
              'Payment',
              'You can pay online (handled securely by Razorpay; we never see your card or UPI PIN) '
                  'or pay by cash/UPI on delivery or at the store, where offered. '
                  'If an order you paid online is cancelled, please visit the store to get your money back.'
            ),
            (
              'Delivery and pickup',
              'Delivery fees, the free-delivery amount and minimum order are shown in the app before you pay. '
                  'Please check items at delivery or pickup and tell us about any problem straight away.'
            ),
            ('Questions', 'For help with an order, $contactLine'),
          ]
        : <(String, String)>[
            (
              'What we collect',
              'Your mobile number (to sign in), your name if you add it, the delivery addresses you save, '
                  'your orders, a device id so we can send order notifications, and error reports '
                  'without personal details (to fix problems in the app).'
            ),
            (
              'Why we use it',
              'Only to run your orders: to sign you in, deliver or hand over your order, contact you about it, '
                  'and send status updates. We do not sell your data or use it for third-party advertising.'
            ),
            (
              'Who we share it with',
              'Supabase (our secure database and sign-in), Razorpay (online payments), '
                  'Firebase Cloud Messaging (notifications) and the SMS provider that sends your sign-in code. '
                  'They process data for us only to provide these services.'
            ),
            (
              'Payments',
              'Card, UPI and bank details are entered on Razorpay\'s secure page. $store never receives or stores them.'
            ),
            (
              'How long we keep it',
              'We keep order records as required for billing and tax. You can ask us to delete your account '
                  'and saved addresses at any time.'
            ),
            (
              'Notifications',
              'You can turn off order notifications any time in your phone\'s settings.'
            ),
            ('Contact', 'To see, correct or delete your data, $contactLine'),
          ];

    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
          title:
              Text(doc == LegalDoc.terms ? 'Terms of use' : 'Privacy policy')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text('Last updated $_updated', style: t.bodySmall),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (title, body) in sections) ...[
                    const SizedBox(height: 12),
                    Text(title,
                        style: t.titleMedium
                            ?.copyWith(color: SatColors.evergreen)),
                    const SizedBox(height: 4),
                    Text(body, style: t.bodyMedium?.copyWith(height: 1.5)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
