import '../../calendar/domain/calendar.dart';
import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_records.dart';
import '../../tasks/domain/task.dart';
import '../../tasks/domain/task_mode.dart';

import 'package:timezone/timezone.dart' as tz;

/// Stable source identity. Recurring activities are explicitly selected occurrences.
class ReminderSource {
  const ReminderSource({
    required this.mode,
    required this.kind,
    required this.id,
    this.occurrenceDate,
  });
  final TaskMode mode;
  final CalendarEntryKind kind;
  final String id;
  final String? occurrenceDate;
  String get key => '${mode.name}/${kind.name}/$id/${occurrenceDate ?? ''}';
  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'kind': kind.name,
    'id': id,
    'date': occurrenceDate,
  };
  factory ReminderSource.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    validateDocumentId(id);
    return ReminderSource(
      mode: TaskMode.values.byName(json['mode'] as String),
      kind: CalendarEntryKind.values.byName(json['kind'] as String),
      id: id,
      occurrenceDate: json['date'] as String?,
    );
  }
}

class Reminder {
  Reminder({
    required this.owner,
    required this.source,
    required this.alarmId,
    this.leadMinutes = 15,
    this.minuteOfDay = 540,
    this.removed = false,
  }) {
    validateDocumentId(owner);
    if (alarmId < 1 ||
        alarmId > 2147483647 ||
        ![0, 5, 15, 60, 1440].contains(leadMinutes) ||
        minuteOfDay < 0 ||
        minuteOfDay > 1439) {
      throw const FormatException('Invalid reminder.');
    }
  }
  final String owner;
  final ReminderSource source;
  final int alarmId, leadMinutes, minuteOfDay;
  final bool removed;
  Reminder removing() => Reminder(
    owner: owner,
    source: source,
    alarmId: alarmId,
    leadMinutes: leadMinutes,
    minuteOfDay: minuteOfDay,
    removed: true,
  );
  Map<String, Object?> toJson() => {
    'owner': owner,
    'source': source.toJson(),
    'alarm': alarmId,
    'lead': leadMinutes,
    'minute': minuteOfDay,
    'removed': removed,
  };
  factory Reminder.fromJson(Map<String, dynamic> json) => Reminder(
    owner: json['owner'] as String,
    source: ReminderSource.fromJson(json['source'] as Map<String, dynamic>),
    alarmId: json['alarm'] as int,
    leadMinutes: json['lead'] as int,
    minuteOfDay: json['minute'] as int,
    removed: json['removed'] as bool,
  );
}

class ReminderTarget {
  const ReminderTarget(this.source, this.title, {this.at, this.date});
  final ReminderSource source;
  final String title;
  final DateTime? at;
  final String? date;
  DateTime fireAt(Reminder reminder, String zone) {
    if (at != null) {
      return at!.toUtc().subtract(Duration(minutes: reminder.leadMinutes));
    }
    final day = DateTime.parse(date!);
    final location = CalendarCalculator.local(
      DateTime.utc(day.year, day.month, day.day),
      zone,
    ).location;
    final wall = tz.TZDateTime(
      location,
      day.year,
      day.month,
      day.day,
      reminder.minuteOfDay ~/ 60,
      reminder.minuteOfDay % 60,
    );
    if (wall.year != day.year ||
        wall.month != day.month ||
        wall.day != day.day ||
        wall.hour != reminder.minuteOfDay ~/ 60 ||
        wall.minute != reminder.minuteOfDay % 60) {
      throw const FormatException(
        'This local time does not exist. Choose another reminder time.',
      );
    }
    return wall.toUtc().subtract(Duration(minutes: reminder.leadMinutes));
  }
}

abstract final class ReminderTargets {
  static ReminderTarget? task(Task task) =>
      task.isCompleted ||
          (task.dueAt == null && task.dueDate == null && task.startsAt == null)
      ? null
      : ReminderTarget(
          ReminderSource(
            mode: task.mode,
            kind: CalendarEntryKind.task,
            id: task.id,
            occurrenceDate: task.repeat == null ? null : task.dueDate,
          ),
          task.title,
          at: task.dueDate == null ? task.dueAt ?? task.startsAt : null,
          date: task.dueDate,
        );
  static ReminderTarget? resolve(
    ReminderSource source,
    PlanningRecords records,
  ) {
    if (source.kind == CalendarEntryKind.task) {
      for (final t in records.tasks) {
        if (t.metadata.id == source.id &&
            t.mode == source.mode &&
            !t.archived) {
          // Historical assignments remain viewable after course archival, but
          // their academic alerts must no longer fire.
          if (t.mode == TaskMode.campus &&
              t.courseId != null &&
              !records.courses.any(
                (c) => c.metadata.id == t.courseId && !c.archived,
              )) {
            return null;
          }
          final date = source.occurrenceDate;
          if (t.repeat case final rule?) {
            if (date == null ||
                !rule.schedule.includes(date) ||
                rule.completed.contains(date)) {
              return null;
            }
            return task(t.toDomain().onDay(date));
          }
          return date == null ? task(t.toDomain()) : null;
        }
      }
      return null;
    }
    if (source.kind == CalendarEntryKind.calendar) {
      for (final e in records.calendar) {
        if (e.metadata.id != source.id || e.mode != source.mode || e.archived) {
          continue;
        }
        if (e.mode == TaskMode.campus && e.sourceType == CalendarSource.task) {
          final task = records.tasks
              .where((t) => t.metadata.id == e.sourceId)
              .firstOrNull;
          if (task?.courseId != null &&
              !records.courses.any(
                (c) => c.metadata.id == task!.courseId && !c.archived,
              )) {
            return null;
          }
        }
        final page = CalendarCalculator.compute(
          records,
          source.mode,
          CalendarSelection(
            CalendarCalculator.local(e.startsAt, records.timeZone),
            view: CalendarView.day,
          ),
        );
        if (page.days
            .expand((d) => d.entries)
            .any(
              (x) =>
                  x.kind == CalendarEntryKind.calendar && x.id == e.metadata.id,
            )) {
          return ReminderTarget(source, e.title, at: e.startsAt);
        }
      }
      return null;
    }
    final day = source.occurrenceDate;
    if (day == null) return null;
    String? zone;
    if (source.kind == CalendarEntryKind.meeting) {
      for (final m in records.meetings) {
        if (m.metadata.id == source.id) zone = m.timeZone;
      }
    }
    if (source.kind == CalendarEntryKind.habit) {
      for (final h in records.habits) {
        if (h.metadata.id == source.id) zone = h.timeZone;
      }
    }
    if (zone == null) return null;
    final page = CalendarCalculator.compute(
      records,
      source.mode,
      CalendarSelection(DateTime.parse(day), view: CalendarView.day),
      timeZone: zone,
    );
    for (final e in page.days.expand((d) => d.entries)) {
      if (e.kind == source.kind && e.id == source.id) {
        return ReminderTarget(source, e.title, at: e.at);
      }
    }
    return null;
  }
}

enum ReminderDelivery {
  scheduled,
  denied,
  disabled,
  expired,
  unsupported,
  failed,
}

abstract interface class ReminderRepository {
  Future<List<Reminder>> read(String owner);
  Future<int> allocateId();
  Future<void> save(Reminder reminder);
  Future<void> delete(String owner, String key);
}

abstract interface class DeviceNotifications {
  bool get supported;
  Future<bool> permission({bool request = false});
  Future<Map<int, String>> pending();
  Future<void> schedule(int id, DateTime at, String fingerprint);
  Future<void> cancel(int id);
  Future<void> cancelAll();
}
