import 'package:flutter_test/flutter_test.dart';

import '../support/navigation.dart';
import 'campus_test.dart' as campus;

void main() {
  for (final path in [
    '/campus/assignments?sort=course',
    '/campus/assignments/new',
    '/campus/courses/course-1/assignments/new',
  ]) {
    testWidgets(
      '$path requires sign-in and preserves the intended Campus route',
      (tester) async {
        await campus.mount(tester, path: path, signedIn: false);
        await tester.pumpAndSettle();
        expect(find.text('Sign in to Tarteeb'), findsOneWidget);
        expect(find.text('Assignment title'), findsNothing);
        await tapVisible(tester, find.text('Enter demo workspace'));
        expect(
          campus.router(tester).routeInformationProvider.value.uri.toString(),
          path,
        );
        expect(
          find.text('Assignments need a signed-in workspace'),
          findsOneWidget,
        );
      },
    );
  }
}
