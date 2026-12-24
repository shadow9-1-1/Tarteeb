import 'package:flutter/material.dart';
import 'package:tarteeb/core/widgets/app_button.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/data/task_calendar_repository.dart';
import 'package:tarteeb/features/shared/reminders/application/reminder_controller.dart';
import 'package:tarteeb/features/shared/reminders/presentation/reminder_control.dart';
import 'package:tarteeb/features/shared/reminders/presentation/reminder_lifecycle.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/navigation.dart';
import '../../../support/reminders.dart';

void main() {
  testWidgets(
    'device failure banner remains scrollable in a short viewport with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 320);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final device = FakeNotifications()..failCancel = true;
      final controller = ReminderController(
        MemoryReminders(),
        device,
        clock: () => reminderNow,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reminderControllerProvider.overrideWithValue(controller),
            calendarRepositoryProvider.overrideWithValue(ReminderRecords()),
          ],
          child: const MaterialApp(
            home: ReminderLifecycle(
              owner: 'alice',
              enabled: true,
              timeZone: 'UTC',
              child: Scaffold(body: Text('Workspace')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Device reminders could not be updated'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      device.failCancel = false;
      await tapVisible(tester, find.text('Retry reminders'));
      expect(
        find.textContaining('Device reminders could not be updated'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'denied permission leaves task creation usable and reminder feedback inline',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final tasks = InMemoryTaskRepository([]);
      final sources = TaskCalendarRepository(tasks);
      final device = FakeNotifications()..allowed = false;
      final controller = ReminderController(
        MemoryReminders(),
        device,
        clock: () => reminderNow,
      );
      addTearDown(controller.dispose);
      final navigation = testNavigation();
      await navigation.initialize();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskRepositoryProvider.overrideWithValue(tasks),
            calendarRepositoryProvider.overrideWithValue(sources),
            reminderControllerProvider.overrideWithValue(controller),
          ],
          child: TarteebApp(
            navigation: navigation,
            demoAccessEnabled: true,
            initialLocation: '/campus/tasks/new',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'Permission-independent task',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '2026-12-05');
      await tapVisible(tester, find.widgetWithText(AppButton, 'Create task'));
      expect(
        (await tasks.fetchTasks(TaskMode.campus)).single.title,
        'Permission-independent task',
      );
      expect(device.requests, 0);
      await tapVisible(tester, find.text('All dates'));
      await tapVisible(tester, find.text('Permission-independent task'));
      await tapVisible(tester, find.text('Save reminder'));
      expect(find.textContaining('Permission denied.'), findsOneWidget);
      expect(device.alarms, isEmpty);
      expect((await tasks.fetchTasks(TaskMode.campus)), hasLength(1));
      await tapVisible(tester, find.text('Remove reminder'));
      expect(find.text('No reminder scheduled'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  for (final scale in [1.0, 3.0]) {
    testWidgets(
      'reminder form handles inline errors and wraps at $scale text scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final device = FakeNotifications();
        final records = ReminderRecords()..date = '2026-12-03';
        final controller = ReminderController(
          MemoryReminders(),
          device,
          clock: () => reminderNow,
        );
        addTearDown(controller.dispose);
        await controller.configure(
          owner: 'alice',
          enabled: true,
          timeZone: 'UTC',
          sources: records,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              reminderControllerProvider.overrideWithValue(controller),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: ReminderControl(
                      source: reminderSource,
                      dateOnly: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tapVisible(tester, find.text('Save reminder'));
        expect(
          find.text('Choose a reminder time in the future.'),
          findsOneWidget,
        );
        expect(device.requests, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
}
