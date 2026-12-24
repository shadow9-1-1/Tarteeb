import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/core/widgets/app_button.dart';
import 'package:tarteeb/core/widgets/app_text_field.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/data/task_calendar_repository.dart';
import 'package:tarteeb/features/shared/holidays/application/holiday_providers.dart';
import 'package:tarteeb/features/shared/holidays/data/nager_holiday_service.dart';
import 'package:tarteeb/features/shared/holidays/domain/holiday_service.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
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
      'invalid schema',
      'offline',
      'HTTP 503',
      'loading',
    ]) {
      for (final warmCache in [
        false,
        if (!['success', 'loading'].contains(scenario)) true,
      ]) {
        testWidgets(
          '${mode.name}: holiday $scenario (cached=$warmCache) keeps planner tasks available',
          (tester) async {
            mockNavigationPreferences();
            final pending = Completer<http.Response>();
            final otherMode = mode == TaskMode.campus
                ? TaskMode.personal
                : TaskMode.campus;
            final existing = Task(
              id: 'existing-${mode.name}',
              title: 'Existing planner task',
              mode: mode,
              dueDate: '2026-12-04',
              notes: 'Keep this local record',
            );
            final other = Task(
              id: 'other-mode',
              title: 'Other mode task',
              mode: otherMode,
            );
            final repository = InMemoryTaskRepository([existing, other]);
            final navigation = await readyNavigation();
            final fetchedAt = DateTime.utc(2026, 12, 4, 10);
            var clock = fetchedAt;
            var seeding = warmCache;
            final clients = <TrackingHolidayClient>[];
            final service = NagerHolidayService(
              clock: () => clock,
              // Exercise the actual response deadline, without throwing a fake
              // TimeoutException. Loading stays pending through the task actions.
              timeout: scenario == 'timeout'
                  ? const Duration(milliseconds: 500)
                  : const Duration(minutes: 2),
              clientFactory: () {
                final client = TrackingHolidayClient((_) async {
                  if (seeding || scenario == 'success') {
                    return holidayResponse();
                  }
                  return switch (scenario) {
                    'timeout' || 'loading' => pending.future,
                    'bad JSON' => http.Response('{broken', 200),
                    'invalid schema' => holidayResponse([
                      holidayJson(name: 'Partial response must not appear'),
                      holidayJson(country: 'EG'),
                    ]),
                    'HTTP 503' => http.Response('Unavailable', 503),
                    _ => throw http.ClientException('Offline'),
                  };
                });
                clients.add(client);
                return client;
              },
            );
            if (warmCache) {
              await service.load(HolidayQuery('US', 2026));
              seeding = false;
              clock = fetchedAt.add(const Duration(days: 3));
            }
            addTearDown(() async {
              if (!pending.isCompleted) pending.complete(holidayResponse());
              await tester.pumpWidget(const SizedBox.shrink());
              await tester.pumpAndSettle();
            });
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
            Finder action(String label) =>
                find.widgetWithText(AppButton, label);
            Future<void> reveal(String title) async {
              await tester.scrollUntilVisible(
                find.text(title),
                180,
                scrollable: find
                    .byWidgetPredicate(
                      (widget) =>
                          widget is Scrollable &&
                          widget.axisDirection == AxisDirection.down,
                    )
                    .last,
                maxScrolls: 20,
              );
              await tester.pumpAndSettle();
            }

            await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Day'));
            expect(find.text(existing.title), findsOneWidget);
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
            if (scenario == 'timeout') {
              await tester.pump(const Duration(seconds: 1));
              await tester.pumpAndSettle();
              expect(pending.isCompleted, isFalse);
              expect(clients.last.closed, isTrue);
            }
            if (scenario == 'success') {
              expect(
                find.textContaining('2026-01-01 — New Year'),
                findsOneWidget,
              );
            } else if (scenario == 'loading') {
              expect(find.textContaining('Loading holidays'), findsOneWidget);
            } else if (warmCache) {
              expect(
                find.textContaining(
                  'Showing saved dates from ${fetchedAt.toIso8601String()}',
                ),
                findsOneWidget,
              );
              expect(
                find.textContaining('they may be out of date'),
                findsOneWidget,
              );
              expect(
                find.textContaining('2026-01-01 — New Year'),
                findsOneWidget,
              );
              expect(
                find.textContaining(clock.toIso8601String()),
                findsNothing,
              );
            } else {
              expect(find.textContaining('No saved dates'), findsOneWidget);
              expect(find.textContaining('New Year'), findsNothing);
            }
            expect(
              find.textContaining('Partial response must not appear'),
              findsNothing,
            );
            // Holiday loading/fallback cannot hide or change local calendar data.
            expect(find.text(existing.title), findsOneWidget);
            expect(find.text(other.title), findsNothing);
            expect(await repository.fetchTasks(mode), [existing]);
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
            expect(tasks, hasLength(2));
            expect(
              tasks.singleWhere((task) => task.id != existing.id).title,
              'Plan despite $scenario',
            );
            await reveal('Plan despite $scenario');
            expect(find.text('Plan despite $scenario'), findsWidgets);
            await reveal(existing.title);
            await tapVisible(tester, find.text(existing.title));
            expect(find.text(existing.notes), findsOneWidget);
            await tapVisible(tester, action('Edit task'));
            final titleField = find.descendant(
              of: find.widgetWithText(AppTextField, 'Task title'),
              matching: find.byType(TextFormField),
            );
            await tester.ensureVisible(titleField);
            await tester.enterText(titleField, 'Edited existing planner task');
            await tapVisible(tester, action('Save changes'));
            await tapVisible(
              tester,
              find.widgetWithText(ChoiceChip, 'Completed'),
            );
            final edited = (await repository.fetchTasks(mode))
                .singleWhere((task) => task.id == existing.id);
            expect(edited.title, 'Edited existing planner task');
            expect(edited.isCompleted, isTrue);
            expect(edited.dueDate, existing.dueDate);
            expect(edited.notes, existing.notes);
            expect(await repository.fetchTasks(otherMode), [other]);
            final router =
                tester
                        .widget<MaterialApp>(find.byType(MaterialApp))
                        .routerConfig!
                    as GoRouter;
            expect(
              router.routeInformationProvider.value.uri.path,
              '/${mode.name}/tasks/${existing.id}',
            );
            if (scenario == 'loading') {
              expect(pending.isCompleted, isFalse);
              expect(clients.last.closed, isFalse);
            }
            // Task reads/writes must not start HTTP requests or automatic retries.
            expect(clients, hasLength(warmCache ? 2 : 1));
            pending.complete(holidayResponse());
            await tester.pumpAndSettle();
            expect(clients.every((client) => client.closed), isTrue);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
}
