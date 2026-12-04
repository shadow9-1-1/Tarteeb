import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/core/widgets/app_button.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/data/task_calendar_repository.dart';
import 'package:tarteeb/features/shared/holidays/application/holiday_providers.dart';
import 'package:tarteeb/features/shared/holidays/data/nager_holiday_service.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'holidays.dart';
import 'navigation.dart';

/// Shared app-flow scenarios run in the host widget runner and device harness.
/// Only HTTP and task storage are substituted; routing, forms, service parsing,
/// fallback, providers, and task actions are the production implementations.
void holidayTaskFlowTests() {
  for (final mode in TaskMode.values) {
    for (final scenario in [
      'success',
      'timeout',
      'bad JSON',
      'offline',
      'loading',
    ]) {
      testWidgets(
        '${mode.name}: holiday $scenario never blocks task creation',
        (tester) async {
          mockNavigationPreferences();
          final pending = Completer<http.Response>();
          final repository = InMemoryTaskRepository([]);
          final navigation = await readyNavigation();
          final service = NagerHolidayService(
            clientFactory: () => TrackingHolidayClient(
              (_) async => switch (scenario) {
                'success' => holidayResponse(),
                'timeout' => throw TimeoutException('Synthetic deadline'),
                'bad JSON' => http.Response('{broken', 200),
                'loading' => pending.future,
                _ => throw http.ClientException('Offline'),
              },
            ),
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                holidayServiceProvider.overrideWithValue(service),
                taskRepositoryProvider.overrideWithValue(repository),
                calendarRepositoryProvider.overrideWithValue(
                  TaskCalendarRepository(repository),
                ),
                appClockProvider.overrideWithValue(
                  () => DateTime.utc(2026, 12, 4),
                ),
              ],
              child: TarteebApp(
                navigation: navigation,
                initialLocation: '/${mode.name}/calendar',
                demoAccessEnabled: true,
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tapVisible(tester, find.text('Public holidays'));
          await tester.enterText(
            find.byKey(const PageStorageKey('holiday-country')),
            'US',
          );
          await tester.enterText(
            find.byKey(const PageStorageKey('holiday-year')),
            '2026',
          );
          await tapVisible(tester, find.text('Show holidays'));
          if (scenario == 'success') {
            expect(
              find.textContaining('2026-01-01 — New Year'),
              findsOneWidget,
            );
          } else if (scenario == 'loading') {
            expect(find.textContaining('Loading holidays'), findsOneWidget);
          } else {
            expect(find.textContaining('No saved dates'), findsOneWidget);
          }
          await tapVisible(
            tester,
            find.widgetWithText(OutlinedButton, 'Create task'),
          );
          await tester.enterText(
            find.byType(TextFormField).first,
            'Plan despite $scenario',
          );
          await tapVisible(
            tester,
            find.widgetWithText(AppButton, 'Create task'),
          );
          final tasks = await repository.fetchTasks(mode);
          expect(tasks.single.title, 'Plan despite $scenario');
          expect(find.text('Plan despite $scenario'), findsWidgets);
          pending.complete(holidayResponse());
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
