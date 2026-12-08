import 'package:customer_app/widgets/banner_carousel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';

Widget host(List<PromoBanner> banners, void Function(PromoBanner) onTap) =>
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
            width: 400, child: BannerCarousel(banners: banners, onTap: onTap)),
      ),
    );

void main() {
  const linked = PromoBanner(
      id: 'a',
      imageUrl: 'https://invalid.test/a.jpg',
      title: 'Dry fruits',
      categoryId: 'c1');
  const plain = PromoBanner(
      id: 'b', imageUrl: 'https://invalid.test/b.jpg', title: 'Welcome');

  testWidgets('nothing is shown without banners', (t) async {
    await t.pumpWidget(host(const [], (_) {}));
    expect(find.byType(PageView), findsNothing);
  });

  testWidgets('a broken image falls back to the title', (t) async {
    await t.pumpWidget(host(const [linked], (_) {}));
    await t.pumpAndSettle();
    expect(find.text('Dry fruits'), findsOneWidget);
  });

  testWidgets('one banner: no dots and no auto-scroll timer', (t) async {
    await t.pumpWidget(host(const [linked], (_) {}));
    expect(find.byType(AnimatedContainer), findsNothing);
  });

  testWidgets('several banners show one dot each and auto-advance', (t) async {
    await t.pumpWidget(host(const [linked, plain], (_) {}));
    expect(find.byType(AnimatedContainer), findsNWidgets(2));
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.text('Welcome'), findsOneWidget);
    await t.pumpWidget(const SizedBox()); // disposes the timer
  });

  testWidgets('tapping a linked banner opens its category', (t) async {
    PromoBanner? tapped;
    await t.pumpWidget(host(const [linked], (b) => tapped = b));
    await t.pumpAndSettle();
    await t.tap(find.byType(InkWell));
    expect(tapped?.id, 'a');
  });

  testWidgets('a banner without a category is not tappable', (t) async {
    PromoBanner? tapped;
    await t.pumpWidget(host(const [plain], (b) => tapped = b));
    await t.pumpAndSettle();
    await t.tap(find.byType(InkWell), warnIfMissed: false);
    expect(tapped, isNull);
  });
}
