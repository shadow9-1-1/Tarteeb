import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/widgets/app_button.dart';
import 'package:tarteeb/core/widgets/app_text_field.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/data/task_calendar_repository.dart';
import 'package:tarteeb/features/shared/reminders/application/reminder_controller.dart';
import 'package:tarteeb/features/shared/reminders/data/plugin_device_notifications.dart';
import 'package:tarteeb/features/shared/reminders/data/preferences_reminder_repository.dart';
import 'package:tarteeb/features/shared/reminders/domain/reminder.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../test/support/navigation.dart';

// Fixed future deadlines keep native alarms away from test execution. Advancing
// the controller clock tests expiry without changing the Android system clock.
final fixtureNow = DateTime.utc(2035, 1, 14, 12);
const namespace = 'notification-lifecycle-test';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const permission = String.fromEnvironment('REMINDER_PERMISSION');
  final granted = permission == 'granted';
  late PluginDeviceNotifications device;
  late PreferencesReminderRepository repository;

  setUp(() async {
    if (defaultTargetPlatform != TargetPlatform.android ||
        appFlavor != 'development' ||
        !['granted', 'denied'].contains(permission)) {
      throw StateError(
        'Use tool/verify_notifications.ps1 on an Android emulator.',
      );
    }
    device = PluginDeviceNotifications();
    expect(
      await device.permission(),
      granted,
      reason: 'The runner must set the real OS notification permission.',
    );
    await device.cancelAll();
    await SharedPreferencesAsync().remove('$namespace.reminders.v1');
    repository = PreferencesReminderRepository(namespace: namespace);
  });
  tearDown(() async {
    await device.cancelAll();
    await SharedPreferencesAsync().remove('$namespace.reminders.v1');
  });

  testWidgets(
    '$permission: task UI remains usable through reminder lifecycle',
    (tester) async {
      final tasks = InMemoryTaskRepository([]);
      final sources = TaskCalendarRepository(tasks);
      final controller = ReminderController(
        repository,
        device,
        clock: () => fixtureNow,
      );
      addTearDown(controller.dispose);
      final navigation = await readyNavigation();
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
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
      Finder action(String label) => find.widgetWithText(AppButton, label);
      Future<void> tap(Finder finder) => tapVisible(tester, finder);
      Future<void> enter(String label, String value) async {
        final field = find.descendant(
          of: find.widgetWithText(AppTextField, label),
          matching: find.byType(TextFormField),
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
      }

      await enter('Task title', 'Notification permission task');
      await enter('Due date (optional)', '2035-01-15');
      await tap(action('Create task'));
      expect(await device.pending(), isEmpty);
      expect(await device.permission(), granted);
      await tap(find.text('Notification permission task'));
      await tap(find.text('Save reminder'));
      final task = (await tasks.fetchTasks(TaskMode.campus)).single;
      final source = ReminderTargets.task(task)!.source;
      final alarmId = (await repository.read('demo')).single.alarmId;
      Future<void> checkDelivery(DateTime fireAt) async {
        expect(
          controller.state.delivery[source.key],
          granted ? ReminderDelivery.scheduled : ReminderDelivery.denied,
        );
        final pending = await device.pending();
        expect(pending, granted ? hasLength(1) : isEmpty);
        if (granted) {
          expect(
            pending[alarmId],
            'demo|${source.key}|${fireAt.microsecondsSinceEpoch}',
          );
          expect(find.text('Scheduled on this device'), findsOneWidget);
        } else {
          expect(
            find.textContaining(
              'Permission denied. Your task or event is still saved.',
            ),
            findsOneWidget,
          );
        }
      }

      await checkDelivery(DateTime.utc(2035, 1, 15, 8, 45));
      await tap(find.byType(DropdownButtonFormField<int>));
      await tap(find.text('1 hour before').last);
      await tap(find.text('Update reminder'));
      expect((await repository.read('demo')).single.alarmId, alarmId);
      expect((await repository.read('demo')).single.leadMinutes, 60);
      await checkDelivery(DateTime.utc(2035, 1, 15, 8));

      // Task writes remain functional after an actual denied reminder request.
      await tap(action('Edit task'));
      await enter('Task title', 'Edited notification task');
      await enter('Due date (optional)', '2035-01-16');
      await tap(action('Save changes'));
      expect(
        (await tasks.fetchTasks(TaskMode.campus)).single.title,
        'Edited notification task',
      );
      await checkDelivery(DateTime.utc(2035, 1, 16, 8));
      await tap(find.text('Remove reminder'));
      expect(await device.pending(), isEmpty);
      expect(await repository.read('demo'), isEmpty);
      await tap(find.text('Save reminder'));
      await tap(find.widgetWithText(ChoiceChip, 'Completed'));
      expect(
        (await tasks.fetchTasks(TaskMode.campus)).single.isCompleted,
        isTrue,
      );
      expect(await device.pending(), isEmpty);
      expect(await repository.read('demo'), isEmpty);
      await tap(find.widgetWithText(ChoiceChip, 'To do'));
      await tap(find.text('Save reminder'));
      await tap(action('Delete task'));
      await tap(action('Delete task').last);
      expect(await tasks.fetchTasks(TaskMode.campus), isEmpty);
      expect(await device.pending(), isEmpty);
      expect(await repository.read('demo'), isEmpty);

      await tap(action('New task'));
      await enter('Task title', 'Still usable after permission decision');
      await tap(action('Create task'));
      expect(
        (await tasks.fetchTasks(TaskMode.campus)).single.title,
        'Still usable after permission decision',
      );
      final router =
          tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
              as GoRouter;
      expect(router.routeInformationProvider.value.uri.path, '/campus/tasks');
      await tap(find.text('Personal').last);
      expect(router.routeInformationProvider.value.uri.path, '/personal');
      expect(await device.permission(), granted);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('$permission: past times, timezone changes and journal recreation', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Text('Native reminder scheduling')),
      ),
    );
    var now = fixtureNow;
    const task = Task(
      id: 'date-only',
      title: 'Date-only fixture',
      mode: TaskMode.campus,
      dueDate: '2035-01-15',
    );
    final tasks = InMemoryTaskRepository([task]);
    final sources = TaskCalendarRepository(tasks);
    final source = ReminderTargets.task(task)!.source;
    var controller = ReminderController(repository, device, clock: () => now);
    addTearDown(() => controller.dispose());
    Future<void> configure(String zone) => controller.configure(
      owner: 'demo',
      enabled: true,
      timeZone: zone,
      sources: sources,
    );
    await configure('UTC');
    expect(
      await controller.save(source, leadMinutes: 0, minuteOfDay: 540),
      isTrue,
    );
    final id = (await repository.read('demo')).single.alarmId;
    final before = await device.pending();
    // Exactly-now and past saves cannot replace an existing future reminder.
    expect(
      await controller.save(source, leadMinutes: 1440, minuteOfDay: 720),
      isFalse,
    );
    expect(controller.state.message, 'Choose a reminder time in the future.');
    expect((await repository.read('demo')).single.leadMinutes, 0);
    expect(await device.pending(), before);
    expect(
      await controller.save(source, leadMinutes: 1440, minuteOfDay: 540),
      isFalse,
    );
    expect(await device.pending(), before);

    await configure('Africa/Cairo');
    expect(
      (await tasks.fetchTasks(TaskMode.campus)).single.dueDate,
      '2035-01-15',
    );
    expect((await repository.read('demo')).single.alarmId, id);
    expect(
      await device.pending(),
      granted
          ? {id: 'demo|${source.key}|${DateTime.utc(2035, 1, 15, 7).microsecondsSinceEpoch}'}
          : isEmpty,
    );
    controller.dispose();
    controller = ReminderController(
      PreferencesReminderRepository(namespace: namespace),
      PluginDeviceNotifications(),
      clock: () => now,
    );
    await configure('Africa/Cairo');
    expect((await repository.read('demo')).single.alarmId, id);
    // The account-zone change makes the saved wall time past. Retain its intent
    // for editing, cancel the native alarm, and never immediately fire it.
    now = DateTime.utc(2035, 1, 15, 8);
    await controller.refresh();
    expect(await device.pending(), isEmpty);
    expect(
      controller.state.delivery[source.key],
      granted ? ReminderDelivery.expired : ReminderDelivery.denied,
    );
    expect(await repository.read('demo'), hasLength(1));
    await configure('UTC');
    expect(
      await device.pending(),
      granted
          ? {id: 'demo|${source.key}|${DateTime.utc(2035, 1, 15, 9).microsecondsSinceEpoch}'}
          : isEmpty,
    );
    await controller.remove(source.key);
    await controller.refresh();
    expect(await device.pending(), isEmpty);
    expect(await repository.read('demo'), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
