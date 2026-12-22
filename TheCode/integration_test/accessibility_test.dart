import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/accessibility.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const width = int.fromEnvironment('ANDROID_TEST_WIDTH');
  for (final arabic in [false, true]) {
    testWidgets(
      'Android ${width}dp dark large text ${arabic ? "Arabic" : "English"}',
      (tester) async {
        expect(appFlavor, 'development');
        // Read the real Android window. No MediaQuery or test view overrides.
        final size = tester.view.physicalSize / tester.view.devicePixelRatio;
        expect(size.width, closeTo(width, 1));
        expect(size.height, greaterThan(size.width));
        await checkPriorityControls(
          tester,
          arabic: arabic,
          brightness: Brightness.dark,
          minimumScale: 1.5,
        );
      },
      skip: width == 0,
    );
  }
}
