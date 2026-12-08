import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';

void main() {
  Future<TextScaler> scalerUnder(
      WidgetTester tester, double systemScale) async {
    late TextScaler seen;
    tester.platformDispatcher.textScaleFactorTestValue = systemScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      builder: satFixedTextScale,
      home: Builder(builder: (c) {
        seen = MediaQuery.textScalerOf(c);
        return const Text('Atta');
      }),
    ));
    return seen;
  }

  for (final scale in [0.85, 1.0, 1.3, 2.0, 3.0]) {
    testWidgets('phone font size x$scale is ignored', (tester) async {
      final s = await scalerUnder(tester, scale);
      expect(s.scale(14), 14);
    });
  }

  testWidgets('builder works when there is no child', (tester) async {
    await tester.pumpWidget(Builder(
        builder: (c) => Directionality(
            textDirection: TextDirection.ltr,
            child: satFixedTextScale(c, null))));
    expect(find.byType(SizedBox), findsOneWidget);
  });
}
