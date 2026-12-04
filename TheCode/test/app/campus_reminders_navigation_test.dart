import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';

import '../support/navigation.dart';
import 'campus_test.dart' as campus;

void main() {
  testWidgets(
    'Campus reminders deep link requires sign-in and restores only in Campus',
    (tester) async {
      await campus.mount(tester, path: '/campus/reminders', signedIn: false);
      await tester.pumpAndSettle();
      expect(find.text('Sign in to Tarteeb'), findsOneWidget);
      await tapVisible(tester, find.text('Enter demo workspace'));
      expect(
        campus.router(tester).routeInformationProvider.value.uri.path,
        '/campus/reminders',
      );
      expect(
        find.text('Campus reminders need a signed-in workspace'),
        findsOneWidget,
      );
      expect(AppRoutes.destination('/personal/reminders'), isNull);
    },
  );
}
