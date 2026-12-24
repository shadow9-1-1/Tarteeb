import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';

import '../features/shared/calendar/calendar_repository_test.dart';
import '../support/navigation.dart';

void main() {
  for (final mode in ['campus', 'personal']) {
    testWidgets('$mode calendar is guarded and restored after sign-in', (
      tester,
    ) async {
      var reads = 0;
      final navigation = testNavigation(
        auth: TestAuthSession(authenticated: false),
      );
      await navigation.initialize();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            calendarRepositoryProvider.overrideWithValue(
              SnapshotCalendar('alice', () async {
                reads++;
                return PlanningRecords(ownerId: 'alice', timeZone: 'UTC');
              }),
            ),
            appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3)),
          ],
          child: TarteebApp(
            navigation: navigation,
            initialLocation: '/$mode/calendar',
            demoAccessEnabled: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reads, 0);
      expect(find.text('Sign in to Tarteeb'), findsOneWidget);
      await tapVisible(tester, find.text('Enter demo workspace'));
      expect(reads, 1);
      final router =
          tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
              as GoRouter;
      expect(router.routeInformationProvider.value.uri.path, '/$mode/calendar');
      expect(AppRoutes.destination('/$mode/calendar'), '/$mode/calendar');
      expect(find.text('Refresh calendar'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
