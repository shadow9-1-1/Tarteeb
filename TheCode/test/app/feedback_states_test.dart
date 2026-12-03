import 'package:flutter_test/flutter_test.dart';

import '../support/feedback_scenario.dart';

void main() {
  testWidgets(
    'FR-S19 loading, empty, validation, network failure and mode-scoped success',
    verifyFeedbackScenario,
  );
}
