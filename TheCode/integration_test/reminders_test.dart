import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tarteeb/features/shared/calendar/data/task_calendar_repository.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/reminders/application/reminder_controller.dart';
import 'package:tarteeb/features/shared/reminders/data/plugin_device_notifications.dart';
import 'package:tarteeb/features/shared/reminders/data/preferences_reminder_repository.dart';
import 'package:tarteeb/features/shared/reminders/domain/reminder.dart';
import 'package:tarteeb/features/shared/tasks/application/task_actions.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

class DeviceTestCalendar implements CalendarRepository {
  DeviceTestCalendar(this.tasks, this.event);
  final TaskCalendarRepository tasks;
  CalendarDocument? event;
  @override
  String get ownerId => 'demo';
  @override
  Future<PlanningRecords> read(TaskMode mode) async {
    final source = await tasks.read(mode);
    return PlanningRecords(
      ownerId: ownerId,
      timeZone: 'UTC',
      tasks: source.tasks,
      calendar: [?event],
    );
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S13 native pending alarms survive recreation, reschedule and cancel',
    (tester) async {
      if (defaultTargetPlatform != TargetPlatform.android ||
          appFlavor != 'development') {
        throw StateError(
          'Use an Android development emulator for notification integration.',
        );
      }
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Text('Local reminder integration')),
        ),
      );
      final device = PluginDeviceNotifications();
      debugPrint('FR-S13: waiting for emulator POST_NOTIFICATIONS permission');
      for (
        var attempt = 0;
        attempt < 90 && !await device.permission();
        attempt++
      ) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      expect(
        await device.permission(),
        isTrue,
        reason: 'Grant the development emulator POST_NOTIFICATIONS permission via adb before running this scenario.',
      );
      final now = DateTime.now().toUtc();
      final namespace =
          'notification-integration-${now.microsecondsSinceEpoch}';
      final repository = PreferencesReminderRepository(namespace: namespace);
      final task = Task(
        id: 'native-task',
        title: 'Fictional device task',
        mode: TaskMode.campus,
        dueAt: now.add(const Duration(hours: 2)),
      );
      final tasks = InMemoryTaskRepository([task]);
      CalendarDocument event(DateTime at) => CalendarDocument(
        metadata: DocumentMetadata(id: 'native-event', ownerId: 'demo'),
        mode: TaskMode.personal,
        title: 'Fictional event',
        startsAt: at,
        endsAt: at.add(const Duration(hours: 1)),
        timeZone: 'UTC',
      );
      final sources = DeviceTestCalendar(
        TaskCalendarRepository(tasks),
        event(now.add(const Duration(hours: 3))),
      );
      var controller = ReminderController(repository, device);
      addTearDown(() async {
        controller.dispose();
        await device.cancelAll();
        await SharedPreferencesAsync().remove('$namespace.reminders.v1');
      });
      await controller.configure(
        owner: 'demo',
        enabled: true,
        timeZone: 'UTC',
        sources: sources,
      );
      final source = ReminderTargets.task(task)!.source;
      expect(
        await controller.save(source, leadMinutes: 15, minuteOfDay: 540),
        isTrue,
      );
      final saved = (await repository.read('demo')).single;
      final id = saved.alarmId;
      expect((await device.pending()).keys, [id]);
      final old = (await device.pending())[id];
      expect(
        await controller.save(source, leadMinutes: 60, minuteOfDay: 540),
        isTrue,
      );
      expect((await device.pending()).keys, [id]);
      expect((await device.pending())[id], isNot(old));
      controller.dispose();
      controller = ReminderController(
        PreferencesReminderRepository(namespace: namespace),
        PluginDeviceNotifications(),
      );
      await controller.configure(
        owner: 'demo',
        enabled: true,
        timeZone: 'UTC',
        sources: sources,
      );
      expect((await device.pending()).keys, [id]);
      final actions = TaskActions(
        tasks,
        (_) {},
        onReminderChange: (mode) async {
          await controller.sourceChanged(mode);
        },
      );
      final updated = await tasks.updateTask(
        Task(
          id: task.id,
          title: task.title,
          mode: task.mode,
          dueAt: now.add(const Duration(hours: 4)),
        ),
      );
      await controller.sourceChanged(TaskMode.campus);
      expect(
        (await device.pending())[id],
        contains('${now.add(const Duration(hours: 3)).microsecondsSinceEpoch}'),
      );
      await actions.setStatus(updated, TaskStatus.completed);
      expect(await device.pending(), isEmpty);
      final reopened = await actions.setStatus(updated, TaskStatus.toDo);
      await controller.save(source, leadMinutes: 15, minuteOfDay: 540);
      expect(await device.pending(), hasLength(1));
      await actions.delete(reopened);
      expect(await device.pending(), isEmpty);
      const eventSource = ReminderSource(
        mode: TaskMode.personal,
        kind: CalendarEntryKind.calendar,
        id: 'native-event',
      );
      await controller.save(eventSource, leadMinutes: 5, minuteOfDay: 540);
      final eventId = (await device.pending()).keys.single;
      sources.event = event(now.add(const Duration(hours: 5)));
      await controller.sourceChanged(TaskMode.personal);
      expect((await device.pending()).keys, [eventId]);
      expect(
        (await device.pending())[eventId],
        contains(
          '${now.add(const Duration(hours: 5)).subtract(const Duration(minutes: 5)).microsecondsSinceEpoch}',
        ),
      );
      await controller.remove(eventSource.key);
      expect(await device.pending(), isEmpty);
      await controller.save(eventSource, leadMinutes: 15, minuteOfDay: 540);
      sources.event = null;
      await controller.sourceChanged(TaskMode.personal);
      expect(await device.pending(), isEmpty);
      sources.event = event(now.add(const Duration(hours: 5)));
      await controller.save(eventSource, leadMinutes: 15, minuteOfDay: 540);
      await controller.configure(
        owner: null,
        enabled: false,
        timeZone: 'UTC',
        sources: null,
      );
      expect(await device.pending(), isEmpty);
      expect(
        (await repository.read('demo')).single.source.key,
        eventSource.key,
      );
    },
  );
}
