import 'dart:async';

import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/reminders/domain/reminder.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

const reminderSource = ReminderSource(
  mode: TaskMode.campus,
  kind: CalendarEntryKind.task,
  id: 'task',
);
final reminderNow = DateTime.utc(2026, 12, 3, 12);

class MemoryReminders implements ReminderRepository {
  final items = <String, Reminder>{};
  int next = 1;
  bool failSave = false;
  @override
  Future<List<Reminder>> read(String owner) async =>
      items.values.where((r) => r.owner == owner).toList();
  @override
  Future<int> allocateId() async => next++;
  @override
  Future<void> save(Reminder r) async {
    if (failSave) throw StateError('Private disk error');
    items['${r.owner}/${r.source.key}'] = r;
  }

  @override
  Future<void> delete(String owner, String key) async {
    items.remove('$owner/$key');
  }
}

class FakeNotifications implements DeviceNotifications {
  @override
  bool supported = true;
  bool allowed = true, failCancel = false, failSchedule = false;
  int requests = 0;
  Completer<void>? scheduleGate;
  final alarms = <int, (DateTime, String)>{};
  final calls = <String>[];
  @override
  Future<bool> permission({bool request = false}) async {
    if (request) requests++;
    return allowed;
  }

  @override
  Future<Map<int, String>> pending() async => {
    for (final e in alarms.entries) e.key: e.value.$2,
  };
  @override
  Future<void> schedule(int id, DateTime at, String fingerprint) async {
    calls.add('schedule:$id');
    await scheduleGate?.future;
    if (failSchedule) throw StateError('Private platform error');
    alarms[id] = (at, fingerprint);
  }

  @override
  Future<void> cancel(int id) async {
    calls.add('cancel:$id');
    if (failCancel) throw StateError('Private cancel failure');
    alarms.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    calls.add('cancelAll');
    if (failCancel) throw StateError('Private cancel failure');
    alarms.clear();
  }
}

class ReminderRecords implements CalendarRepository {
  ReminderRecords([this.ownerId = 'alice']);
  @override
  final String ownerId;
  bool fail = false, missing = false, completed = false;
  DateTime due = reminderNow.add(const Duration(hours: 2));
  String? date;
  Completer<void>? gate;
  @override
  Future<PlanningRecords> read(TaskMode mode) async {
    await gate?.future;
    if (fail) throw StateError('Private remote error');
    return PlanningRecords(
      ownerId: ownerId,
      timeZone: 'UTC',
      tasks: [
        if (!missing)
          TaskDocument(
            metadata: DocumentMetadata(id: 'task', ownerId: ownerId),
            mode: TaskMode.campus,
            title: 'Private task',
            status: completed ? TaskStatus.completed : TaskStatus.toDo,
            dueAt: date == null ? due : null,
            dueDate: date,
          ),
      ],
    );
  }
}
