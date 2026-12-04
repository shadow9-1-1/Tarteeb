import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/campus/domain/campus_reminders.dart';
import 'package:tarteeb/features/campus/domain/course_detail.dart';
import 'package:tarteeb/features/shared/calendar/data/planning_calendar_repository.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/reminders/application/reminder_controller.dart';
import 'package:tarteeb/features/shared/reminders/domain/reminder.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/campus_reminders.dart';
import '../../support/reminders.dart';

void main() {
  test('Campus candidates isolate linked deadlines/events and individual future classes', () async {
    final store = campusReminderStore();
    final sources = PlanningCalendarRepository(
      firestorePlanningRepositories(store),
    );
    final records = await sources.read(TaskMode.campus);
    final page = CampusReminderCalculator.compute(records, campusReminderNow);
    expect(page.assignments.map((e) => e.target.title), ['Course report']);
    expect(page.events.map((e) => e.target.title), ['Computing exam']);
    expect(page.classes.map((e) => e.target.title), ['Computing lecture']);
    expect(
      page.classes.single.target.source.key,
      'campus/meeting/class/2026-12-08',
    );
    expect(
      page.classes.single.target.at!.toUtc(),
      DateTime.utc(2026, 12, 8, 12),
    );
    expect(page.events.single.target.source.id, 'exam');
    expect(() => page.events.clear(), throwsUnsupportedError);
    final next = CampusReminderCalculator.compute(
      records,
      campusReminderNow,
      weekOf: DateTime.utc(2026, 12, 14),
    );
    expect(next.classes.single.target.source.occurrenceDate, '2026-12-15');
    expect(
      next.assignments.single.target.source.key,
      page.assignments.single.target.source.key,
    );
  });
  test('class identity uses its own calendar date even across account-zone midnight', () async {
    final store = campusReminderStore();
    patchCampusRecord(store, DocumentKind.meeting, 'class', {
      'timeZone': 'Asia/Tokyo',
      'startMinute': 30,
      'endMinute': 90,
    });
    final records = await PlanningCalendarRepository(
      firestorePlanningRepositories(store),
    ).read(TaskMode.campus);
    final item = CampusReminderCalculator.compute(
      records,
      campusReminderNow,
      timeZone: 'UTC',
    ).classes.single;
    expect(item.target.source.occurrenceDate, '2026-12-08');
    expect(item.target.at!.toUtc(), DateTime.utc(2026, 12, 7, 15, 30));
    expect(
      ReminderTargets.resolve(item.target.source, records)!.at!.toUtc(),
      item.target.at!.toUtc(),
    );
  });
  test(
    'course details expose real event IDs and class occurrence identities',
    () async {
      final records = await PlanningCalendarRepository(
        firestorePlanningRepositories(campusReminderStore()),
      ).read(TaskMode.campus);
      final detail = CourseDetailCalculator.compute(
        records,
        'course',
        campusReminderNow,
      )!;
      expect(detail.eventReminders.values.map((t) => t.source.key).toSet(), {
        'campus/meeting/class/2026-12-08',
        'campus/calendar/exam/',
      });
      expect(() => detail.eventReminders.clear(), throwsUnsupportedError);
    },
  );
  test('saved academic alerts reschedule under the same IDs and cancel after source deletion', () async {
    final store = campusReminderStore();
    final sources = PlanningCalendarRepository(
      firestorePlanningRepositories(store),
    );
    final preferences = MemoryReminders(), device = FakeNotifications();
    final controller = ReminderController(
      preferences,
      device,
      clock: () => campusReminderNow,
    );
    addTearDown(controller.dispose);
    await controller.configure(
      owner: 'alice',
      enabled: true,
      timeZone: 'Africa/Cairo',
      sources: sources,
    );
    final page = CampusReminderCalculator.compute(
      await sources.read(TaskMode.campus),
      campusReminderNow,
    );
    final targets = [
      page.assignments.single.target,
      page.events.single.target,
      page.classes.single.target,
    ];
    for (final target in targets) {
      expect(
        await controller.save(target.source, leadMinutes: 15, minuteOfDay: 540),
        isTrue,
      );
    }
    final original = {
      for (final r in await preferences.read('alice')) r.source.kind: r.alarmId,
    };
    expect(
      device.alarms[original[CalendarEntryKind.task]]!.$1,
      DateTime.utc(2026, 12, 8, 6, 45),
    );
    patchCampusRecord(store, DocumentKind.task, 'assignment', {
      'dueDate': '2026-12-10',
    });
    patchCampusRecord(store, DocumentKind.calendar, 'exam', {
      'startsAt': DateTime.utc(2026, 12, 9, 15),
      'endsAt': DateTime.utc(2026, 12, 9, 17),
    });
    patchCampusRecord(store, DocumentKind.meeting, 'class', {
      'startMinute': 16 * 60,
      'endMinute': 17 * 60,
    });
    await controller.sourceChanged(TaskMode.campus);
    expect(device.alarms.keys.toSet(), original.values.toSet());
    expect(
      device.alarms[original[CalendarEntryKind.task]]!.$1,
      DateTime.utc(2026, 12, 10, 6, 45),
    );
    expect(
      device.alarms[original[CalendarEntryKind.calendar]]!.$1,
      DateTime.utc(2026, 12, 9, 14, 45),
    );
    expect(
      device.alarms[original[CalendarEntryKind.meeting]]!.$1,
      DateTime.utc(2026, 12, 8, 13, 45),
    );
    for (final (kind, id, sourceKind) in [
      (DocumentKind.task, 'assignment', CalendarEntryKind.task),
      (DocumentKind.calendar, 'exam', CalendarEntryKind.calendar),
      (DocumentKind.meeting, 'class', CalendarEntryKind.meeting),
    ]) {
      patchCampusRecord(store, kind, id, {'archived': true});
      await controller.sourceChanged(TaskMode.campus);
      expect(device.alarms.containsKey(original[sourceKind]), isFalse);
    }
    expect(await preferences.read('alice'), isEmpty);
  });
  test('archiving a course cancels all its academic alerts but retains unrelated reminders', () async {
    final store = campusReminderStore();
    final sources = PlanningCalendarRepository(
      firestorePlanningRepositories(store),
    );
    final preferences = MemoryReminders(), device = FakeNotifications();
    final controller = ReminderController(
      preferences,
      device,
      clock: () => campusReminderNow,
    );
    addTearDown(controller.dispose);
    await controller.configure(
      owner: 'alice',
      enabled: true,
      timeZone: 'UTC',
      sources: sources,
    );
    final page = CampusReminderCalculator.compute(
      await sources.read(TaskMode.campus),
      campusReminderNow,
    );
    for (final target in [
      page.assignments.single.target,
      page.events.single.target,
      page.classes.single.target,
    ]) {
      await controller.save(target.source, leadMinutes: 5, minuteOfDay: 540);
    }
    const generic = ReminderSource(
      mode: TaskMode.campus,
      kind: CalendarEntryKind.task,
      id: 'generic',
    );
    await controller.save(generic, leadMinutes: 5, minuteOfDay: 540);
    patchCampusRecord(store, DocumentKind.course, 'course', {'archived': true});
    await controller.sourceChanged(TaskMode.campus);
    expect(await device.pending(), hasLength(1));
    expect((await preferences.read('alice')).single.source.key, generic.key);
    final empty = CampusReminderCalculator.compute(
      await sources.read(TaskMode.campus),
      campusReminderNow,
    );
    expect([...empty.assignments, ...empty.events, ...empty.classes], isEmpty);
  });
  test('failed reload cancels old class/exam alarms, retains intents and retries safely', () async {
    final store = campusReminderStore();
    final sources = PlanningCalendarRepository(
      firestorePlanningRepositories(store),
    );
    final preferences = MemoryReminders(), device = FakeNotifications();
    final controller = ReminderController(
      preferences,
      device,
      clock: () => campusReminderNow,
    );
    addTearDown(controller.dispose);
    await controller.configure(
      owner: 'alice',
      enabled: true,
      timeZone: 'UTC',
      sources: sources,
    );
    final page = CampusReminderCalculator.compute(
      await sources.read(TaskMode.campus),
      campusReminderNow,
    );
    for (final target in [
      page.events.single.target,
      page.classes.single.target,
    ]) {
      await controller.save(target.source, leadMinutes: 5, minuteOfDay: 540);
    }
    final ids = device.alarms.keys.toSet();
    store.readError = StateError('Private backend failure');
    expect(await controller.sourceChanged(TaskMode.campus), isFalse);
    expect(device.alarms, isEmpty);
    expect(await preferences.read('alice'), hasLength(2));
    expect(controller.state.message, isNot(contains('Private')));
    store.readError = null;
    expect(await controller.refresh(), isTrue);
    expect(device.alarms.keys.toSet(), ids);
  });
  test(
    'a removed class date cannot be silently moved to another occurrence',
    () async {
      final store = campusReminderStore();
      final sources = PlanningCalendarRepository(
        firestorePlanningRepositories(store),
      );
      final source = CampusReminderCalculator.compute(
        await sources.read(TaskMode.campus),
        campusReminderNow,
      ).classes.single.target.source;
      patchCampusRecord(store, DocumentKind.meeting, 'class', {'weekday': 3});
      expect(
        ReminderTargets.resolve(source, await sources.read(TaskMode.campus)),
        isNull,
      );
    },
  );
}
