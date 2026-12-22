import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/calendar/application/schedule_review.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/calendar/domain/schedule_conflict.dart';

void main() {
  final midnight = DateTime.utc(2028, 3, 1);
  DateTime at(int minute) => midnight.add(Duration(minutes: minute));
  CalendarEntry entry(String id, int start, int end, {String? title}) =>
      CalendarEntry(
        id: id,
        kind: CalendarEntryKind.calendar,
        title: title ?? id,
        at: at(start),
        until: at(end),
      );
  final draft = entry('draft', -30, 30);
  ScheduleReview review(Iterable<CalendarEntry> saved, {String zone = 'UTC'}) =>
      ScheduleReview(zone, ScheduleConflict.forDraft(draft, saved));

  test('FR-I01 half-open intervals, containment, self, point reminders and stable ties', () {
    final saved = [
      entry('right', 30, 60),
      entry('left', -60, -30),
      entry('draft', -40, -5),
      entry('outer', -120, 80),
      entry('inner', 5, 10),
      entry('equal', -30, 30),
      CalendarEntry(
        id: 'point',
        kind: CalendarEntryKind.task,
        title: 'Deadline',
        at: at(3),
      ),
      const CalendarEntry(
        id: 'all',
        kind: CalendarEntryKind.habit,
        title: 'Habit',
        date: '2028-02-29',
      ),
    ];
    for (final order in [saved, saved.reversed]) {
      final result = review(order).conflicts;
      expect(result.map((c) => c.second.id), ['equal', 'outer', 'inner']);
      expect(result.first.start, at(-30));
      expect(result.first.end, at(30));
    }
    expect(
      () => ScheduleConflict.forDraft(entry('invalid', 1, 1), saved),
      throwsFormatException,
    );
  });

  test('only a matching fresh conflict list accepts Keep both', () async {
    final a = entry('a', -60, 5), b = entry('b', 3, 10);
    final reads = [
      review([a]),
      review([a, b]),
      review([entry('a', -60, 5, title: 'Renamed'), b]),
      review([entry('a', -60, 5, title: 'Renamed'), entry('b', 3, 12)]),
      review([entry('b', 3, 12), entry('a', -60, 5, title: 'Renamed')]),
    ];
    final prompts = <bool>[];
    expect(
      await ScheduleReview.confirm(
        isCurrent: () => true,
        read: () async => reads.removeAt(0),
        ask: (value, changed) async {
          prompts.add(changed);
          return true;
        },
        retry: (_) async => false,
      ),
      isTrue,
    );
    expect(prompts, [false, true, true, true]);
    expect(reads, isEmpty);
  });

  test('failed checks do not authorize saving, retry reads again, and cancel stops', () async {
    var reads = 0, retries = 0;
    final kept = await ScheduleReview.confirm(
      isCurrent: () => true,
      read: () async {
        reads++;
        if (reads == 1) throw StateError('offline');
        return review([entry('new', 1, 4)]);
      },
      retry: (_) async {
        retries++;
        return true;
      },
      ask: (value, changed) async => false,
    );
    expect(kept, isFalse);
    expect((reads, retries), (2, 1));
    expect(
      await ScheduleReview.confirm(
        isCurrent: () => true,
        read: () async => throw StateError('offline'),
        retry: (_) async => false,
        ask: (_, _) async => true,
      ),
      isFalse,
    );
  });

  test('an owner change during a clear read or after consent aborts', () async {
    for (final duringRead in [true, false]) {
      var current = true;
      final result = await ScheduleReview.confirm(
        isCurrent: () => current,
        read: () async {
          if (duringRead) {
            current = false;
            return review([]);
          }
          return review([entry('a', -40, 0)]);
        },
        ask: (_, _) async {
          current = false;
          return true;
        },
        retry: (_) async => false,
      );
      expect(result, isFalse);
    }
  });
}
