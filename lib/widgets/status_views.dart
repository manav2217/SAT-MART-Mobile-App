import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';
import '../store.dart';

/// Band shown at the top of screens while the server can't be reached
/// (Stitch "13. Offline State"). Disappears by itself once back online.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  static const _bg = Color(0xFFFEE2E2);
  static const _fg = Color(0xFFB91C1C);

  @override
  Widget build(BuildContext context) {
    final store = context.watch<StoreState>();
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: !store.offline
          ? const SizedBox(width: double.infinity)
          : Material(
              color: _bg,
              child: InkWell(
                onTap: store.retryNow,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(16, 11, 16, 11),
                  child: Row(
                    children: [
                      Icon(Icons.cloud_off_outlined, size: 20, color: _fg),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text('No internet connection. Retrying…',
                            style: TextStyle(
                                fontFamily: SatFonts.body,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _fg)),
                      ),
                      Text('Retry now',
                          style: TextStyle(
                              fontFamily: SatFonts.body,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _fg,
                              decoration: TextDecoration.underline,
                              decorationColor: _fg)),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// Friendly full-area error with a "Try again" button, used instead of raw
/// errors. Network problems get the offline card (and a reminder that the
/// cart is kept); other errors get a generic "Something went wrong".
class ErrorRetry extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  final bool compact;
  const ErrorRetry(
      {super.key,
      required this.error,
      required this.onRetry,
      this.compact = false});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // The store keeps its error as text, so also trust its offline flag.
    final offline = isNetworkError(error) ||
        error == offlineMessage ||
        context.watch<StoreState>().offline;
    final title = offline ? "You're offline right now" : 'Something went wrong';
    final message = offline
        ? 'No internet connection. Check your mobile data or Wi-Fi.'
        : friendlyError(error);
    final icon = offline ? Icons.wifi_off_rounded : Icons.error_outline;

    if (compact) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 32, color: SatColors.muted),
          const SizedBox(height: 8),
          Text(message,
              textAlign: TextAlign.center,
              style: t.bodyMedium?.copyWith(color: SatColors.muted)),
          TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again')),
        ]),
      );
    }

    final cartCount = context.watch<Cart>().count;
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: c.maxHeight.isFinite ? c.maxHeight - 48 : 0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: SatColors.line),
                ),
                child: Column(children: [
                  Container(
                    width: 112,
                    height: 112,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                        color: Color(0xFFE5ECEA), shape: BoxShape.circle),
                    child: CircleAvatar(
                      radius: 38,
                      backgroundColor: offline
                          ? const Color(0xFFD1FAE5)
                          : const Color(0xFFFEE2E2),
                      child: Icon(icon,
                          size: 36,
                          color: offline
                              ? SatColors.evergreen
                              : const Color(0xFFB91C1C)),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: t.titleLarge?.copyWith(fontSize: 22)),
                  const SizedBox(height: 8),
                  Text(message,
                      textAlign: TextAlign.center,
                      style: t.bodyMedium
                          ?.copyWith(color: SatColors.muted, height: 1.45)),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: 240,
                    height: 52,
                    child: FilledButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Try again')),
                  ),
                ]),
              ),
              if (offline && cartCount > 0) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                      color: const Color(0xFFD1FAE5),
                      borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    const CircleAvatar(
                      radius: 22,
                      backgroundColor: Colors.white,
                      child: Icon(Icons.shopping_bag_outlined,
                          color: SatColors.evergreen),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Your cart is safe',
                                style: t.titleSmall
                                    ?.copyWith(color: SatColors.evergreen)),
                            Text(
                                '$cartCount item${cartCount == 1 ? '' : 's'} kept. '
                                'You can check out once you are back online.',
                                style: t.bodySmall
                                    ?.copyWith(color: SatColors.evergreen)),
                          ]),
                    ),
                  ]),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// When a screen's own request fails because of the network, let the store
/// start its background retries; it reloads every screen once back online.
void reportIfOffline(BuildContext context, Object error) {
  if (!isNetworkError(error)) return;
  final store = context.read<StoreState>();
  if (!store.offline) store.load(silent: true);
}
