import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:tarteeb/features/shared/reminders/data/preferences_reminder_repository.dart';
import 'package:tarteeb/features/shared/reminders/domain/reminder.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/reminders.dart';

void main() {
  test('meeting and habit occurrence identities survive time changes and reject inactive sources', () {
    DocumentMetadata meta(String id) =>
        DocumentMetadata(id: id, ownerId: 'alice');
    PlanningRecords records(int hour, {bool archived = false}) =>
        PlanningRecords(
          ownerId: 'alice',
          timeZone: 'UTC',
          courses: [
            CourseDocument(
              metadata: meta('course'),
              code: 'CS',
              title: 'Course',
              term: 'Fall',
              archived: archived,
            ),
          ],
          meetings: [
            MeetingDocument(
              metadata: meta('meeting'),
              courseId: 'course',
              title: 'Lecture',
              meetingKind: MeetingKind.lecture,
              weekday: 4,
              startMinute: hour * 60,
              endMinute: hour * 60 + 30,
              timeZone: 'Africa/Cairo',
              validFrom: '2026-12-01',
              validUntil: '2026-12-31',
            ),
          ],
          habits: [
            HabitDocument(
              metadata: meta('habit'),
              title: 'Read',
              weekdays: [4],
              reminderMinute: hour * 60,
              timeZone: 'Africa/Cairo',
              startDate: '2026-12-01',
              archived: archived,
            ),
          ],
        );
    for (final (kind, id, mode) in [
      (CalendarEntryKind.meeting, 'meeting', TaskMode.campus),
      (CalendarEntryKind.habit, 'habit', TaskMode.personal),
    ]) {
      final source = ReminderSource(
        mode: mode,
        kind: kind,
        id: id,
        occurrenceDate: '2026-12-03',
      );
      expect(
        ReminderTargets.resolve(source, records(14))!.at!.toUtc(),
        DateTime.utc(2026, 12, 3, 12),
      );
      expect(
        ReminderTargets.resolve(source, records(15))!.at!.toUtc(),
        DateTime.utc(2026, 12, 3, 13),
      );
      expect(
        ReminderTargets.resolve(source, records(15, archived: true)),
        isNull,
      );
    }
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  test('device preferences are owner-scoped and namespace-isolated across repository recreation', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final first = PreferencesReminderRepository(namespace: 'development');
    final id = await first.allocateId();
    await first.save(
      Reminder(owner: 'alice', source: reminderSource, alarmId: id),
    );
    final next = PreferencesReminderRepository(namespace: 'development');
    expect((await next.read('alice')).single.alarmId, id);
    expect(await next.read('bob'), isEmpty);
    final bobId = await next.allocateId();
    expect(bobId, isNot(id));
    await next.save(
      Reminder(owner: 'bob', source: reminderSource, alarmId: bobId),
    );
    await next.delete('bob', reminderSource.key);
    expect(await next.read('alice'), hasLength(1));
    expect(
      await PreferencesReminderRepository(namespace: 'production')
          .read('alice'),
      isEmpty,
    );
  });
  test(
    'invalid reminder fields and nonexistent DST wall times are rejected',
    () {
      expect(
        () => Reminder(owner: 'alice', source: reminderSource, alarmId: 0),
        throwsFormatException,
      );
      final r = Reminder(
        owner: 'alice',
        source: reminderSource,
        alarmId: 1,
        minuteOfDay: 150,
      );
      final target = ReminderTarget(reminderSource, 'DST', date: '2026-03-08');
      expect(() => target.fireAt(r, 'America/New_York'), throwsFormatException);
    },
  );
}
