import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/feedback_scenario.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('FR-S19 native feedback states and recovery', (tester) async {
    if (appFlavor != 'development') {
      throw StateError('Use the development flavor.');
    }
    await verifyFeedbackScenario(tester);
  });
}
