import 'package:flutter/material.dart';

/// SAT MART brand palette ("Kirana Modern", branding/screens/kirana_modern/DESIGN.md).
class SatColors {
  static const evergreen = Color(0xFF064E3B); // primary: CTAs, titles, prices
  static const teal = Color(0xFF0F766E); // accents, selected chips, icons
  static const turmeric =
      Color(0xFFF59E0B); // offer badges & "View Cart" only (dark text)
  static const sprout = Color(0xFF10B981); // in stock, success
  static const pearl = Color(0xFFF8FAFC); // page background
  static const mint = Color(0xFFF0FDF4); // highlight panels
  static const mintBorder = Color(0xFFA7F3D0);
  static const ink = Color(0xFF1F2937); // body text, text on turmeric
  static const muted = Color(0xFF6B7280); // pack sizes, secondary text
  static const faint = Color(0xFF9CA3AF); // struck-through MRP, placeholders
  static const line = Color(0xFFE2E8F0); // card & input borders
}

/// Kept for older call sites.
const satGreen = SatColors.evergreen;

/// Brand images bundled in sat_core (see assets/branding).
class SatBrand {
  static const _p = 'packages/sat_core/assets/branding';
  static const logoMark = '$_p/logo_mark.png';

  /// White bag with gold "SAT" (for dark backgrounds, e.g. the splash).
  static const logoWhite = '$_p/logo_white.png';
  static const lockupVertical = '$_p/lockup_vertical.png';
  static const wordmarkHorizontal = '$_p/wordmark_horizontal.png';
  static const wordmarkClean = '$_p/wordmark_clean.png';
}

/// Brand fonts bundled in sat_core (assets/fonts, SIL OFL).
class SatFonts {
  /// Body, labels, product names.
  static const body = 'packages/sat_core/HankenGrotesk';

  /// Screen titles, section headings, prices.
  static const display = 'packages/sat_core/BricolageGrotesque';
}

/// Text styles from the design system that aren't part of Material's TextTheme.
class SatText {
  /// Selling price, e.g. "₹279" on product cards.
  static const price = TextStyle(
      fontFamily: SatFonts.display,
      fontSize: 20,
      fontWeight: FontWeight.w800,
      height: 1.2,
      color: SatColors.evergreen);

  /// Big price on product details / bill totals.
  static const priceHero = TextStyle(
      fontFamily: SatFonts.display,
      fontSize: 24,
      fontWeight: FontWeight.w800,
      height: 1.1,
      color: SatColors.evergreen);

  /// Struck-through MRP next to a price.
  static const mrp = TextStyle(
      fontFamily: SatFonts.body,
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: SatColors.faint,
      decoration: TextDecoration.lineThrough,
      decorationColor: SatColors.faint);

  /// "11% OFF" badge text (on turmeric).
  static const badge = TextStyle(
      fontFamily: SatFonts.body,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.2,
      color: SatColors.evergreen);
}

/// Use as `MaterialApp.builder`. Keeps text at the designed size when the
/// phone's (or browser's) font-size setting is changed, so layouts don't
/// overflow or wrap.
Widget satFixedTextScale(BuildContext context, Widget? child) =>
    MediaQuery.withNoTextScaling(child: child ?? const SizedBox.shrink());

TextTheme _textTheme(TextTheme base, Color ink) {
  TextStyle d(TextStyle? s, double size, FontWeight w) =>
      (s ?? const TextStyle()).copyWith(
          fontFamily: SatFonts.display,
          fontSize: size,
          fontWeight: w,
          color: ink);
  TextStyle b(TextStyle? s, double size, FontWeight w, {Color? color}) =>
      (s ?? const TextStyle()).copyWith(
          fontFamily: SatFonts.body,
          fontSize: size,
          fontWeight: w,
          color: color ?? ink);
  return base.copyWith(
    displayLarge: d(base.displayLarge, 40, FontWeight.w800),
    displayMedium: d(base.displayMedium, 34, FontWeight.w800),
    displaySmall: d(base.displaySmall, 30, FontWeight.w700),
    headlineLarge: d(base.headlineLarge, 26, FontWeight.w700),
    headlineMedium: d(base.headlineMedium, 24, FontWeight.w700),
    headlineSmall: d(base.headlineSmall, 22, FontWeight.w700),
    titleLarge: d(base.titleLarge, 20, FontWeight.w700),
    titleMedium: b(base.titleMedium, 16, FontWeight.w600),
    titleSmall: b(base.titleSmall, 14, FontWeight.w600),
    bodyLarge: b(base.bodyLarge, 16, FontWeight.w400),
    bodyMedium: b(base.bodyMedium, 14, FontWeight.w400),
    bodySmall: b(base.bodySmall, 12, FontWeight.w400, color: SatColors.muted),
    labelLarge: b(base.labelLarge, 15, FontWeight.w700),
    labelMedium: b(base.labelMedium, 13, FontWeight.w600),
    labelSmall: b(base.labelSmall, 12, FontWeight.w600),
  );
}

ThemeData satTheme({Brightness brightness = Brightness.light}) {
  final light = brightness == Brightness.light;
  final base = ColorScheme.fromSeed(
      seedColor: SatColors.evergreen, brightness: brightness);
  final scheme = light
      ? base.copyWith(
          primary: SatColors.evergreen,
          onPrimary: Colors.white,
          secondary: SatColors.teal,
          onSecondary: Colors.white,
          // Offer badges ("10% OFF") use tertiary: turmeric with dark text for contrast.
          tertiary: SatColors.turmeric,
          onTertiary: SatColors.evergreen,
          surface: SatColors.pearl,
          onSurface: SatColors.ink,
          outline: SatColors.faint,
          outlineVariant: SatColors.line,
        )
      : base;
  final ink = light ? SatColors.ink : scheme.onSurface;
  const pill = StadiumBorder();

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: SatFonts.body,
    textTheme: _textTheme(ThemeData(brightness: brightness).textTheme, ink),
    scaffoldBackgroundColor: light ? SatColors.pearl : null,
    appBarTheme: AppBarTheme(
      backgroundColor: light ? Colors.white : null,
      foregroundColor: light ? SatColors.evergreen : null,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      titleTextStyle: TextStyle(
          fontFamily: SatFonts.display,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: light ? SatColors.evergreen : null),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: SatColors.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: pill,
        minimumSize: const Size(64, 48),
        textStyle: const TextStyle(
            fontFamily: SatFonts.body,
            fontSize: 15,
            fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: pill,
        minimumSize: const Size(64, 44),
        foregroundColor: SatColors.evergreen,
        side: const BorderSide(color: SatColors.evergreen, width: 1.5),
        textStyle: const TextStyle(
            fontFamily: SatFonts.body,
            fontSize: 14,
            fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: SatColors.teal,
        textStyle: const TextStyle(
            fontFamily: SatFonts.body,
            fontSize: 14,
            fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: pill,
      side: const BorderSide(color: SatColors.line),
      backgroundColor: Colors.white,
      selectedColor: SatColors.teal,
      labelStyle: const TextStyle(
          fontFamily: SatFonts.body, fontSize: 13, fontWeight: FontWeight.w600),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: SatColors.mint,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: SatFonts.body,
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: s.contains(WidgetState.selected)
                ? SatColors.evergreen
                : SatColors.muted,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? SatColors.evergreen
              : SatColors.muted)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: SatColors.line)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: SatColors.line)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: SatColors.teal, width: 1.5)),
      hintStyle: const TextStyle(color: SatColors.faint),
    ),
    dividerTheme: const DividerThemeData(color: SatColors.line, space: 1),
  );
}
