import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/calendar/presentation/calendar_views.dart';
import 'package:tarteeb/features/shared/focus/application/focus_session_records.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_session_history.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_deadline.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  const zone = 'America/New_York';
  const mode = TaskMode.campus;
  final metadata = DocumentMetadata(
    id: 'boundary',
    ownerId: 'alice',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  for (final (start, end, first, last) in [
    (DateTime.utc(2026, 3, 8, 6, 55), DateTime.utc(2026, 3, 8, 7, 5), 1, 3),
    (DateTime.utc(2026, 11, 1, 5, 55), DateTime.utc(2026, 11, 1, 6, 5), 1, 1),
  ]) {
    test(
      'New York transition at $start round-trips UTC and shows one local event',
      () {
        final event = CalendarDocument(
          metadata: metadata,
          mode: mode,
          title: 'Review',
          startsAt: CalendarCalculator.local(start, zone),
          endsAt: CalendarCalculator.local(end, zone),
          timeZone: zone,
        );
        const codec = DocumentCodecs.calendar;
        final wire = codec.toFirestore(event);
        expect(wire['startsAt'], Timestamp.fromDate(start));
        expect(wire['endsAt'], Timestamp.fromDate(end));
        final json = codec.toJson(
          codec.fromFirestore('boundary', 'alice', wire),
        );
        expect(json['startsAt'], start.toIso8601String());
        expect(json['endsAt'], end.toIso8601String());
        final saved = codec.fromJson('boundary', 'alice', json);
        expect(saved.startsAt.isUtc && saved.endsAt.isUtc, isTrue);
        expect(saved.timeZone, zone);
        final records = PlanningRecords(
          ownerId: 'alice',
          timeZone: zone,
          calendar: [saved],
        );
        final page = CalendarCalculator.compute(
          records,
          mode,
          CalendarSelection(start, view: CalendarView.day),
        );
        final entry = page.days.single.entries.single;
        final a = CalendarCalculator.local(entry.at!, page.timeZone);
        final b = CalendarCalculator.local(entry.until!, page.timeZone);
        expect((a.hour, a.minute), (first, 55));
        expect((b.hour, b.minute), (last, 5));
        expect(b.difference(a), const Duration(minutes: 10));
        // Changing display zone moves the event into the previous day in Hawaii.
        final west = CalendarCalculator.compute(
          records,
          mode,
          CalendarSelection(
            start.subtract(const Duration(days: 1)),
            view: CalendarView.day,
          ),
          timeZone: 'Pacific/Honolulu',
        );
        expect(west.days.single.entries.single.at, start);
      },
    );
  }

  for (final (date, midnight, next) in [
    ('2026-03-08', DateTime.utc(2026, 3, 8, 5), DateTime.utc(2026, 3, 9, 4)),
    ('2026-11-01', DateTime.utc(2026, 11, 1, 4), DateTime.utc(2026, 11, 2, 5)),
  ]) {
    test(
      'date-only deadline covers the whole ${next.difference(midnight).inHours}-hour day',
      () {
        final task = TaskDocument(
          metadata: metadata,
          mode: mode,
          title: 'Due',
          dueDate: date,
        );
        const codec = DocumentCodecs.tasks;
        final wire = codec.toFirestore(task);
        expect(wire['dueDate'], date);
        expect(wire['dueAt'], isNull);
        final saved = codec.fromFirestore('boundary', 'alice', wire);
        final records = PlanningRecords(
          ownerId: 'alice',
          timeZone: zone,
          tasks: [saved],
        );
        for (final displayZone in [
          zone,
          'Pacific/Kiritimati',
          'Pacific/Honolulu',
        ]) {
          final page = CalendarCalculator.compute(
            records,
            mode,
            CalendarSelection(midnight, view: CalendarView.week),
            timeZone: displayZone,
          );
          final only = page.days.singleWhere((day) => day.entries.isNotEmpty);
          expect(only.key, date);
          expect(only.entries.single.allDay, isTrue);
        }
        bool overdue(DateTime now) => TaskDeadline.isOverdue(
          saved.toDomain(),
          now: now,
          today: CalendarCalculator.local(now, zone),
        );
        expect(overdue(midnight), isFalse);
        expect(
          overdue(next.subtract(const Duration(microseconds: 1))),
          isFalse,
        );
        expect(overdue(next), isTrue);
      },
    );
  }

  testWidgets(
    'calendar and history distinguish both sides of the repeated hour',
    (tester) async {
      final start = DateTime.utc(2026, 11, 1, 5, 55);
      final end = DateTime.utc(2026, 11, 1, 6, 5);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountSettingsStateProvider.overrideWith(
              (ref) => Stream.value(
                const AccountSettingsState(
                  AccountSettingsStatus.ready,
                  settings: AppSettings(timeZone: zone),
                ),
              ),
            ),
            focusSessionHistoryProvider(mode).overrideWith(
              (ref) async => [
                FocusDocument(
                  metadata: metadata,
                  mode: mode,
                  startedAt: start,
                  endedAt: end,
                  durationSeconds: 600,
                ),
              ],
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ListView(
                children: [
                  CalendarEntryCard(
                    entry: CalendarEntry(
                      id: 'event',
                      kind: CalendarEntryKind.calendar,
                      title: 'Review',
                      at: start,
                      until: end,
                    ),
                    mode: mode,
                    timeZone: zone,
                  ),
                  const FocusSessionHistory(mode: mode),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(RegExp(r'1:55.*UTC-04:00.*1:05.*UTC-05:00')),
        findsOneWidget,
      );
      expect(
        find.text('Started 2026-11-01 01:55:00 UTC-04:00 · $zone'),
        findsOneWidget,
      );
      expect(
        find.text('Ended 2026-11-01 01:05:00 UTC-05:00 · $zone'),
        findsOneWidget,
      );
      expect(find.text('10m 0s focused'), findsOneWidget);
    },
  );
}
