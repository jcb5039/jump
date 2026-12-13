import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jump/design_system/text_scale_limit.dart';

void main() {
  for (final (phone, expected) in [
    (1.0, 1.0),
    (1.1, 1.1),
    (1.35, 1.2),
    (2.0, 1.2),
  ]) {
    testWidgets('폰 글자 $phone배면 앱 글자는 $expected배', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = phone;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      late double scale;
      await tester.pumpWidget(
        MaterialApp(
          builder: limitTextScale,
          home: Builder(
            builder: (context) {
              scale = MediaQuery.textScalerOf(context).scale(10) / 10;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(scale, closeTo(expected, 1e-9));
    });
  }
}
