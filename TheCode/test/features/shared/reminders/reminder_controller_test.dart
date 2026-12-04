import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/reminders/application/reminder_controller.dart';
import 'package:tarteeb/features/shared/reminders/domain/reminder.dart';
import 'package:tarteeb/features/shared/tasks/application/task_actions.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/reminders.dart';

void main() {
  late MemoryReminders repository;
  late FakeNotifications device;
  late ReminderRecords records;
  late ReminderController controller;
  setUp(() async {
    repository = MemoryReminders();
    device = FakeNotifications();
    records = ReminderRecords();
    controller = ReminderController(
      repository,
      device,
      clock: () => reminderNow,
    );
    await controller.configure(
      owner: 'alice',
      enabled: true,
      timeZone: 'UTC',
      sources: records,
    );
  });
  tearDown(() => controller.dispose());
  Future<bool> save([int lead = 15]) =>
      controller.save(reminderSource, leadMinutes: lead, minuteOfDay: 540);
  test('edit cancels previous alarm and reuses id; removal persists across recreation', () async {
    expect(await save(), isTrue);
    final id = device.alarms.keys.single;
    expect(
      device.alarms[id]!.$1,
      records.due.subtract(const Duration(minutes: 15)),
    );
    device.calls.clear();
    await save(60);
    expect(device.alarms.keys, [id]);
    expect(
      device.calls.indexOf('cancel:$id'),
      lessThan(device.calls.indexOf('schedule:$id')),
    );
    expect(
      device.alarms[id]!.$1,
      records.due.subtract(const Duration(hours: 1)),
    );
    await controller.remove(reminderSource.key);
    expect(device.alarms, isEmpty);
    expect(await repository.read('alice'), isEmpty);
    final next = ReminderController(
      repository,
      device,
      clock: () => reminderNow,
    );
    addTearDown(next.dispose);
    await next.configure(
      owner: 'alice',
      enabled: true,
      timeZone: 'UTC',
      sources: records,
    );
    expect(device.alarms, isEmpty);
  });
  test('date/time edits reschedule, completion and deletion cancel, and refresh failure cannot leave old alarm', () async {
    await save();
    final id = device.alarms.keys.single;
    records.due = records.due.add(const Duration(hours: 3));
    await controller.sourceChanged(TaskMode.campus);
    expect(
      device.alarms[id]!.$1,
      records.due.subtract(const Duration(minutes: 15)),
    );
    records.fail = true;
    expect(await controller.sourceChanged(TaskMode.campus), isFalse);
    expect(device.alarms, isEmpty);
    expect(controller.state.message, isNotNull);
    records.fail = false;
    await controller.refresh();
    expect(device.alarms, hasLength(1));
    records.completed = true;
    await controller.sourceChanged(TaskMode.campus);
    expect(device.alarms, isEmpty);
    expect(await repository.read('alice'), isEmpty);
    records.completed = false;
    await save();
    records.missing = true;
    await controller.sourceChanged(TaskMode.campus);
    expect(device.alarms, isEmpty);
    expect(await repository.read('alice'), isEmpty);
  });
  test('permission denial never blocks task creation and only Save requests permission', () async {
    device.allowed = false;
    await save();
    expect(
      controller.state.delivery[reminderSource.key],
      ReminderDelivery.denied,
    );
    expect(device.alarms, isEmpty);
    final requests = device.requests;
    final tasks = InMemoryTaskRepository([]);
    final actions = TaskActions(
      tasks,
      (_) {},
      onReminderChange: (mode) async {
        await controller.sourceChanged(mode);
      },
    );
    final saved = await actions.save(
      mode: TaskMode.personal,
      title: 'Created with denied permission',
      notes: '',
      priority: TaskPriority.normal,
      status: TaskStatus.toDo,
    );
    expect((await tasks.fetchTasks(TaskMode.personal)).single.id, saved.id);
    await controller.refresh();
    expect(device.requests, requests);
    device.allowed = true;
    await controller.refresh();
    expect(device.alarms, hasLength(1));
    await controller.configure(
      owner: 'alice',
      enabled: false,
      timeZone: 'UTC',
      sources: records,
    );
    expect(device.alarms, isEmpty);
    expect(
      controller.state.delivery[reminderSource.key],
      ReminderDelivery.disabled,
    );
  });
  test(
    'cancel and schedule failures retain journal intent for explicit retry',
    () async {
      await save();
      device.failCancel = true;
      expect(await controller.remove(reminderSource.key), isFalse);
      expect((await repository.read('alice')).single.removed, isTrue);
      device.failCancel = false;
      await controller.refresh();
      expect(device.alarms, isEmpty);
      expect(await repository.read('alice'), isEmpty);
      device.failSchedule = true;
      expect(await save(), isFalse);
      expect(
        controller.state.delivery[reminderSource.key],
        ReminderDelivery.failed,
      );
      expect(await repository.read('alice'), hasLength(1));
      device.failSchedule = false;
      await controller.refresh();
      expect(device.alarms, hasLength(1));
    },
  );
  test('late scheduling is cancelled on owner change; other accounts cannot see preferences', () async {
    device.scheduleGate = Completer<void>();
    final saving = save();
    while (!device.calls.any((c) => c.startsWith('schedule:'))) {
      await Future<void>.delayed(Duration.zero);
    }
    final switched = controller.configure(
      owner: 'bob',
      enabled: true,
      timeZone: 'UTC',
      sources: ReminderRecords('bob'),
    );
    device.scheduleGate!.complete();
    await saving;
    await switched;
    expect(device.alarms, isEmpty);
    expect(controller.state.owner, 'bob');
    expect(controller.state.reminders, isEmpty);
    expect(await repository.read('alice'), hasLength(1));
    await controller.configure(
      owner: 'alice',
      enabled: true,
      timeZone: 'UTC',
      sources: records,
    );
    expect(device.alarms, hasLength(1));
    await controller.configure(
      owner: null,
      enabled: false,
      timeZone: 'UTC',
      sources: null,
    );
    expect(device.alarms, isEmpty);
  });
  test(
    'date-only reminders follow account timezone without changing the deadline',
    () async {
      records.date = '2026-12-04';
      await save(0);
      expect(device.alarms.values.single.$1, DateTime.utc(2026, 12, 4, 9));
      await controller.configure(
        owner: 'alice',
        enabled: true,
        timeZone: 'Africa/Cairo',
        sources: records,
      );
      expect(device.alarms.values.single.$1, DateTime.utc(2026, 12, 4, 7));
      expect(records.date, '2026-12-04');
      expect(
        await controller.save(
          reminderSource,
          leadMinutes: 1440,
          minuteOfDay: 540,
        ),
        isFalse,
      );
      expect(controller.state.message, 'Choose a reminder time in the future.');
      expect(device.alarms, hasLength(1));
    },
  );
  test(
    'duplicate saves serialize and cold-start reconciliation reuses stored IDs',
    () async {
      await Future.wait([save(), save(5)]);
      expect(device.alarms, hasLength(1));
      expect(await repository.read('alice'), hasLength(1));
      final id = device.alarms.keys.single;
      final next = ReminderController(
        repository,
        device,
        clock: () => reminderNow,
      );
      addTearDown(next.dispose);
      await next.configure(
        owner: 'alice',
        enabled: true,
        timeZone: 'UTC',
        sources: records,
      );
      expect(device.alarms.keys.single, id);
      device.calls.clear();
      await next.refresh();
      expect(device.calls.where((c) => c.startsWith('schedule')), isEmpty);
    },
  );
  test(
    'past and exactly-now reminders do not persist or request permission',
    () async {
      for (final due in [
        reminderNow,
        reminderNow.subtract(const Duration(minutes: 1)),
      ]) {
        records.due = due;
        expect(await save(0), isFalse);
        expect(controller.state.inputError, isTrue);
        expect(
          controller.state.message,
          'Choose a reminder time in the future.',
        );
        expect(await repository.read('alice'), isEmpty);
        expect(device.requests, 0);
        expect(device.alarms, isEmpty);
      }
    },
  );
  test('expiry at the exact fire time cancels the alarm and retains editable intent', () async {
    var now = reminderNow;
    controller.dispose();
    controller = ReminderController(repository, device, clock: () => now);
    await controller.configure(
      owner: 'alice',
      enabled: true,
      timeZone: 'UTC',
      sources: records,
    );
    await save();
    final id = device.alarms.keys.single;
    now = device.alarms[id]!.$1;
    await controller.refresh();
    expect(device.alarms, isEmpty);
    expect(
      controller.state.delivery[reminderSource.key],
      ReminderDelivery.expired,
    );
    expect((await repository.read('alice')).single.alarmId, id);
    device.calls.clear();
    await controller.refresh();
    expect(device.calls.where((call) => call.startsWith('schedule:')), isEmpty);
    records.due = now.add(const Duration(hours: 2));
    await controller.sourceChanged(TaskMode.campus);
    expect(device.alarms.keys, [id]);
    expect(
      controller.state.delivery[reminderSource.key],
      ReminderDelivery.scheduled,
    );
  });
  test('grant after a denied timezone edit uses the current zone; absolute times do not shift', () async {
    records.date = '2026-12-04';
    device.allowed = false;
    await save(0);
    final id = (await repository.read('alice')).single.alarmId;
    await controller.configure(
      owner: 'alice',
      enabled: true,
      timeZone: 'Africa/Cairo',
      sources: records,
    );
    expect(device.alarms, isEmpty);
    expect(
      controller.state.delivery[reminderSource.key],
      ReminderDelivery.denied,
    );
    final requests = device.requests;
    device.allowed = true;
    await controller.refresh();
    expect(device.alarms[id]!.$1, DateTime.utc(2026, 12, 4, 7));
    expect(device.requests, requests);
    records.date = null;
    records.due = reminderNow.add(const Duration(days: 1));
    await controller.sourceChanged(TaskMode.campus);
    final instant = device.alarms[id]!.$1;
    await controller.configure(
      owner: 'alice',
      enabled: true,
      timeZone: 'America/New_York',
      sources: records,
    );
    expect(device.alarms[id]!.$1, instant);
    expect(instant, records.due);
  });
  test('permission revocation and failed account-switch cancellation recover without old-owner alarms', () async {
    await save();
    device.allowed = false;
    await controller.refresh();
    expect(device.alarms, isEmpty);
    records.completed = true;
    await controller.sourceChanged(TaskMode.campus);
    expect(await repository.read('alice'), isEmpty);
    records.completed = false;
    device.allowed = true;
    await save();
    device.failCancel = true;
    expect(
      await controller.configure(
        owner: 'bob',
        enabled: true,
        timeZone: 'UTC',
        sources: ReminderRecords('bob'),
      ),
      isFalse,
    );
    device.failCancel = false;
    await controller.refresh();
    expect(device.alarms, isEmpty);
    expect(controller.state.owner, 'bob');
    expect(controller.state.reminders, isEmpty);
  });
}
