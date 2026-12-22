import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../personal/personal_time_block_widget_test.dart' as demo;
import 'calendar_repository_test.dart' show SnapshotCalendar;
import 'calendar_test.dart' show event;
import 'calendar_widget_test.dart' show mount, tap;

void main() {
  final empty = PlanningRecords(ownerId: 'alice', timeZone: 'UTC');
  final busy = PlanningRecords(
    ownerId: 'alice',
    timeZone: 'UTC',
    calendar: [
      event(
        'block',
        DateTime.utc(2026, 12, 3, 9),
        DateTime.utc(2026, 12, 3, 12),
      ),
    ],
  );
  final search = find.text('Check availability');
  Future<void> open(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tap(tester, find.text('Find free time'));
    expect(find.text('Study hours'), findsOneWidget);
  }

  Future<void> setField(WidgetTester tester, String label, String text) async {
    final field = find.widgetWithText(TextFormField, label);
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'uses the selected day, invalidates results on edit and distinguishes fully occupied from empty',
    (tester) async {
      var reads = 0;
      await mount(tester, () async {
        reads++;
        return busy;
      });
      await open(tester);
      await tap(tester, search);
      expect(find.text('08:00 – 09:00'), findsOneWidget);
      expect(find.text('12:00 – 17:00'), findsOneWidget);
      await setField(tester, 'Start time', '18:00');
      expect(find.textContaining('Free intervals'), findsNothing);
      await tap(tester, search);
      expect(find.text('End time must be after start time.'), findsOneWidget);
      expect(reads, 2);
      await setField(tester, 'Start time', '09:00');
      await setField(tester, 'End time', '12:00');
      await tap(tester, search);
      expect(find.textContaining('No free time'), findsOneWidget);
      await setField(tester, 'Date', '2026-12-04');
      await tap(tester, search);
      expect(find.text('09:00 – 12:00'), findsOneWidget);
      await tap(tester, find.byTooltip('Close'));
      expect(find.text('Study hours'), findsNothing);
    },
  );

  testWidgets(
    'failed fresh read hides old availability, retry rechecks and changed account clears it',
    (tester) async {
      final next = Completer<PlanningRecords>();
      var reads = 0;
      final scope = await mount(
        tester,
        () async => switch (++reads) {
          1 || 2 => empty,
          3 => next.future,
          _ => busy,
        },
      );
      await open(tester);
      await tap(tester, search);
      expect(find.text('08:00 – 17:00'), findsOneWidget);
      await tester.tap(search);
      await tester.pump();
      await tester.pump();
      expect(find.text('Checking calendar…'), findsOneWidget);
      expect(find.textContaining('Free intervals'), findsNothing);
      next.completeError(StateError('PRIVATE'));
      await tester.pumpAndSettle();
      expect(find.textContaining('PRIVATE'), findsNothing);
      expect(find.textContaining('No free time'), findsNothing);
      await tap(tester, find.text('Retry search'));
      expect(find.text('12:00 – 17:00'), findsOneWidget);
      scope.updateOverrides([
        calendarRepositoryProvider.overrideWithValue(
          SnapshotCalendar(
            'bob',
            () async => PlanningRecords(ownerId: 'bob', timeZone: 'UTC'),
          ),
        ),
        appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 12)),
      ]);
      await tester.pumpAndSettle();
      expect(find.textContaining('Your account changed'), findsOneWidget);
      expect(find.textContaining('Free intervals'), findsNothing);
    },
  );

  testWidgets('demo calendars use separate session tasks, classes and exams', (
    tester,
  ) async {
    final scope = await demo.mount(tester);
    await scope
        .read(taskRepositoryProvider)
        .createTask(
          mode: TaskMode.personal,
          title: 'Write',
          startsAt: DateTime.utc(2026, 11, 11, 8),
          endsAt: DateTime.utc(2026, 11, 11, 9),
          dueDate: '2026-11-12',
        );
    await demo.go(tester, '/personal/calendar');
    await tap(tester, find.text('Find free time'));
    expect(find.text('Working hours'), findsOneWidget);
    await setField(tester, 'Date', '2026-11-11');
    await tap(tester, search);
    expect(find.text('09:00 – 17:00'), findsOneWidget);
    await tap(tester, find.byTooltip('Close'));
    await demo.go(tester, '/campus/calendar');
    await open(tester);
    await setField(tester, 'Date', '2026-11-11');
    await tap(tester, search);
    // The 11:00 exam overlaps the noon class.
    for (final gap in [
      '08:00 – 09:00',
      '10:30 – 11:00',
      '13:30 – 15:00',
      '16:00 – 17:00',
    ]) {
      expect(find.text(gap), findsOneWidget);
    }
    await tap(tester, find.byTooltip('Close'));
  });

  testWidgets('narrow display with large text allows an end at midnight', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(tester, () async => empty);
    await open(tester);
    await setField(tester, 'End time', '24:00');
    await tap(tester, search);
    expect(find.text('08:00 – 24:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
