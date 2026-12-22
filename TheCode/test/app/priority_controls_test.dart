import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/accessibility.dart';

void main() {
  for (final (size, scale, brightness) in [
    (const Size(320, 568), 2.0, Brightness.dark),
    (const Size(360, 740), 3.0, Brightness.light),
    (const Size(800, 1200), 2.0, Brightness.dark),
    (const Size(800, 1200), 1.0, Brightness.light),
  ]) {
    for (final arabic in [false, true]) {
      testWidgets(
        'priority controls $size ${scale}x ${brightness.name} ${arabic ? "ar" : "en"}',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          await checkPriorityControls(
            tester,
            arabic: arabic,
            brightness: brightness,
            minimumScale: scale,
          );
        },
      );
    }
  }
}
