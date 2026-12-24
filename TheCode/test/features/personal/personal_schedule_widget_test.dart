import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/widgets/app_text_field.dart';
import 'package:tarteeb/features/personal/application/time_block_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/personal/presentation/personal_conflicts.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/calendar/domain/schedule_conflict.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'personal_time_block_widget_test.dart' show field, go, mount, tap;

class ControlledEvents extends InMemoryTimeBlockRepository {
  ControlledEvents() : super('demo');
  Completer<void>? gate;
  bool fail = false;
  @override
  Future<List<CalendarDocument>> list(TaskMode mode) async {
    await gate?.future;
    if (fail) throw const RepositoryFailure(FailureKind.network);
    return super.list(mode);
  }
}

Future<void> propose(WidgetTester tester, String title) async {
  await tap(tester, 'Add time block');
  await tester.enterText(field('Title'), title);
  await tap(tester, 'Save time block');
}

void main() {
  testWidgets(
    'conflict details expand at large text and disambiguate a fall-back hour',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final conflicts = ScheduleConflict.detect([
        for (var i = 1; i <= 4; i++)
          CalendarEntry(
            id: '$i',
            title: 'Activity $i',
            kind: CalendarEntryKind.calendar,
            at: DateTime.utc(2026, 11, 1, 5, 45),
            until: DateTime.utc(2026, 11, 1, 6, 15),
          ),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: PersonalConflictPanel(
                conflicts: conflicts,
                zone: 'America/New_York',
              ),
            ),
          ),
        ),
      );
      expect(find.text('6 schedule conflicts'), findsOneWidget);
      expect(
        find.textContaining('01:45 UTC-04:00–01:15 UTC-05:00'),
        findsNWidgets(3),
      );
      await tap(tester, 'Show more conflicts (3)');
      expect(
        find.textContaining('01:45 UTC-04:00–01:15 UTC-05:00'),
        findsNWidgets(6),
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'adjust retains input, keep both persists, all Personal views recompute without Campus leakage',
    (tester) async {
      final container = await mount(tester);
      final blocks = container.read(timeBlockRepositoryProvider)!;
      await propose(tester, 'Read');
      await propose(tester, 'Swim');
      expect(find.text('Schedule conflict'), findsOneWidget);
      expect(find.text('2028-02-29 09:00–10:00 · UTC'), findsOneWidget);
      await tap(tester, 'Adjust time');
      expect(
        tester.widget<TextFormField>(field('Title')).controller!.text,
        'Swim',
      );
      expect((await blocks.list(TaskMode.personal)).single.title, 'Read');
      await tester.enterText(field('Start time'), '09:30');
      await tap(tester, 'Save time block');
      const overlap = '2028-02-29 09:30–10:00 · UTC';
      expect(find.text(overlap), findsOneWidget);
      await tap(tester, 'Keep both');
      expect(find.text('1 schedule conflict'), findsOneWidget);
      expect(find.text(overlap), findsOneWidget);
      expect((await blocks.list(TaskMode.personal)).map((b) => b.title), [
        'Read',
        'Swim',
      ]);
      await tap(tester, 'Week');
      expect(find.text(overlap), findsOneWidget);
      await go(tester, '/personal');
      expect(find.text('View Tasks'), findsOneWidget);
      await go(tester, '/personal/calendar');
      for (final view in ['Month', 'Week', 'Day']) {
        await tap(tester, view);
        expect(find.text(overlap), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();
      expect(find.text('1 schedule conflict'), findsNothing);
      await go(tester, '/campus/calendar');
      expect(find.text(overlap), findsNothing);
      await go(tester, '/personal/planner');
      expect(find.text(overlap), findsOneWidget);
    },
  );

  testWidgets(
    'a scheduled task warns against a block, rescheduling to the boundary clears the conflict',
    (tester) async {
      final container = await mount(tester);
      final tasks = container.read(taskRepositoryProvider);
      await tasks.createTask(
        mode: TaskMode.personal,
        title: 'Shopping',
        dueDate: '2028-03-10',
      );
      await propose(tester, 'Breakfast');
      await tap(tester, 'Schedule');
      await tap(tester, 'Save plan');
      expect(find.text('Schedule conflict'), findsOneWidget);
      await tap(tester, 'Keep both');
      expect(find.text('1 schedule conflict'), findsOneWidget);
      await tap(tester, 'Reschedule');
      await tester.enterText(field('Start time'), '10:00');
      await tester.enterText(field('End time'), '11:00');
      await tap(tester, 'Save plan');
      expect(find.text('Schedule conflict'), findsNothing);
      expect(find.text('1 schedule conflict'), findsNothing);
      final saved = (await tasks.fetchTasks(TaskMode.personal)).single;
      expect(saved.startsAt, DateTime.utc(2028, 2, 29, 10));
      expect(saved.dueDate, '2028-03-10');
    },
  );

  testWidgets(
    'direct Personal task creation checks instants using the editor device clock',
    (tester) async {
      final container = await mount(tester);
      final blocks = container.read(timeBlockRepositoryProvider)!;
      await TimeBlockDraft(blocks).create(
        title: 'Lesson',
        start: DateTime(2028, 2, 29, 9),
        end: DateTime(2028, 2, 29, 10),
        zone: 'UTC',
      );
      await go(tester, '/personal/tasks/new');
      for (final entry in {
        'Task title': 'Cooking',
        'Start date': '2028-02-29',
        'Start time': '09:45',
        'End date': '2028-02-29',
        'End time': '10:15',
      }.entries) {
        await tester.enterText(
          find.widgetWithText(AppTextField, entry.key),
          entry.value,
        );
      }
      // The submit spinner runs until the user dismisses the warning.
      final submit = find.text('Create task').last;
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Schedule conflict'), findsOneWidget);
      expect(find.text('Lesson'), findsOneWidget);
      await tester.tap(find.text('Keep both'));
      await tester.pumpAndSettle();
      expect(
        (await container
                .read(taskRepositoryProvider)
                .fetchTasks(TaskMode.personal))
            .single
            .title,
        'Cooking',
      );
    },
  );

  testWidgets(
    'pending and failed reads keep the draft and retry checks the latest schedule',
    (tester) async {
      final events = ControlledEvents();
      await mount(tester, blocks: () => events);
      await propose(tester, 'First');
      events.gate = Completer<void>();
      events.fail = true;
      await propose(tester, 'Next');
      expect(find.text('Checking schedule…'), findsOneWidget);
      expect(tester.widget<TextFormField>(field('Title')).enabled, isFalse);
      events.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Could not check your schedule'), findsOneWidget);
      events.fail = false;
      await tap(tester, 'Retry check');
      expect(find.text('Schedule conflict'), findsOneWidget);
      await tap(tester, 'Adjust time');
      expect(
        tester.widget<TextFormField>(field('Title')).controller!.text,
        'Next',
      );
      expect((await events.list(TaskMode.personal)).single.title, 'First');
    },
  );

  testWidgets('consent cannot follow a change of owner', (tester) async {
    final first = InMemoryTimeBlockRepository('demo');
    var active = first;
    final container = await mount(tester, blocks: () => active);
    await propose(tester, 'Private');
    await propose(tester, 'Proposed');
    active = InMemoryTimeBlockRepository('bob');
    container.invalidate(timeBlockRepositoryProvider);
    await tester.pumpAndSettle();
    await tap(tester, 'Keep both');
    expect(await active.list(TaskMode.personal), isEmpty);
    expect((await first.list(TaskMode.personal)).single.title, 'Private');
  });
}
