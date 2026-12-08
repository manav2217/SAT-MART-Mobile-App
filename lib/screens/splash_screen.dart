import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../store.dart';

/// App version shown on the splash (keep in sync with pubspec.yaml `version`).
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');

/// Shows the branded intro (Stitch "0. Splash Screen") right after the system
/// splash, while store data loads, then fades to [child].
/// Visible for at least [minimum] (so it doesn't flash) and at most [maximum]
/// (so a slow or offline network never blocks the app).
class SplashGate extends StatefulWidget {
  final Widget child;
  final Duration minimum;
  final Duration maximum;
  const SplashGate({
    super.key,
    required this.child,
    this.minimum = const Duration(milliseconds: 1200),
    this.maximum = const Duration(milliseconds: 3000),
  });

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _minDone = false, _maxDone = false;
  Timer? _min, _max;

  @override
  void initState() {
    super.initState();
    _min = Timer(widget.minimum, () => setState(() => _minDone = true));
    _max = Timer(widget.maximum, () => setState(() => _maxDone = true));
  }

  @override
  void dispose() {
    _min?.cancel();
    _max?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loading = context.select<StoreState, bool>((s) => s.loading);
    final done = _maxDone || (_minDone && !loading);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: done
          ? KeyedSubtree(key: const ValueKey('app'), child: widget.child)
          : const SplashScreen(key: ValueKey('splash')),
    );
  }
}

/// Dark evergreen intro with the logo, name, tagline and the
/// "A Unit of Shree Ashapura Traders" line.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect "remove animations" accessibility settings.
    if (MediaQuery.of(context).disableAnimations) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const mint = Color(0xFFB0F0D6);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: SatColors.evergreen,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF064E3B),
                    Color(0xFF043E2F),
                    Color(0xFF022C22)
                  ],
                ),
              ),
            ),
            // Soft glows (radial gradients instead of blur: cheap on low-end phones).
            const Positioned(
                top: -120,
                right: -120,
                child: _Glow(size: 320, color: SatColors.teal, opacity: 0.35)),
            const Positioned(
                bottom: -130,
                left: -130,
                child:
                    _Glow(size: 350, color: SatColors.turmeric, opacity: 0.18)),
            SafeArea(
              child: Column(
                children: [
                  const Spacer(flex: 3),
                  SizedBox(
                    width: 190,
                    height: 190,
                    child: AnimatedBuilder(
                      animation: _pulse,
                      builder: (_, child) {
                        final t = _pulse.value;
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            // Expanding pulse ring.
                            Opacity(
                              opacity: (1 - t) * 0.45,
                              child: Container(
                                width: 140 + 50 * t,
                                height: 140 + 50 * t,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: SatColors.turmeric
                                          .withValues(alpha: 0.6),
                                      width: 2),
                                ),
                              ),
                            ),
                            child!,
                          ],
                        );
                      },
                      child: Container(
                        width: 136,
                        height: 136,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.10),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22)),
                        ),
                        child: Image.asset(SatBrand.logoWhite,
                            semanticLabel: 'SAT MART'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: 'SAT ', style: TextStyle(color: Colors.white)),
                      TextSpan(
                          text: 'MART',
                          style: TextStyle(color: SatColors.turmeric)),
                    ]),
                    style: TextStyle(
                        fontFamily: SatFonts.display,
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                        height: 1.1),
                  ),
                  const SizedBox(height: 8),
                  const Text('Kirana  •  Cosmetics  •  Daily Needs',
                      style: TextStyle(
                          fontFamily: SatFonts.body,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: mint)),
                  const SizedBox(height: 22),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: ShapeDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      shape: StadiumBorder(
                          side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.18))),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_outlined, size: 16, color: mint),
                        SizedBox(width: 6),
                        Text('A Unit of Shree Ashapura Traders',
                            style: TextStyle(
                                fontFamily: SatFonts.body,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white)),
                      ],
                    ),
                  ),
                  const Spacer(flex: 3),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.eco_outlined,
                          size: 18, color: Color(0xFFADEDD3)),
                      SizedBox(width: 6),
                      Text('Your Neighbourhood Kirana Store',
                          style: TextStyle(
                              fontFamily: SatFonts.body,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFADEDD3))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('v$appVersion',
                      style: TextStyle(
                          fontFamily: SatFonts.body,
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.5))),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final double size;
  final Color color;
  final double opacity;
  const _Glow({required this.size, required this.color, required this.opacity});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [
              color.withValues(alpha: opacity),
              color.withValues(alpha: 0)
            ]),
          ),
        ),
      );
}
