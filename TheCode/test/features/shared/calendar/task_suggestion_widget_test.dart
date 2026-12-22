import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/personal/domain/personal_schedule.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/data/task_calendar_repository.dart';
import 'package:tarteeb/features/shared/calendar/domain/task_suggestion.dart';
import 'package:tarteeb/features/shared/calendar/presentation/calendar_screen.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'calendar_widget_test.dart' show tap;

const mode = TaskMode.personal;
DateTime at(int hour, [int minute = 0]) =>
    DateTime.utc(2027, 1, 4, hour, minute);

class _Tasks extends InMemoryTaskRepository {
  _Tasks({bool multiple = false})
    : super([
        Task(
          id: 'a',
          title: 'Write',
          mode: mode,
          startsAt: at(18),
          endsAt: at(18, 30),
          dueDate: '2027-01-05',
        ),
        if (multiple) const Task(id: 'b', title: 'Walk', mode: mode),
      ]);
  int writes = 0;
  bool uncertain = false, failRead = false;
  Completer<void>? gate;
  @override
  Future<List<Task>> fetchTasks(TaskMode mode) {
    if (failRead) throw const RepositoryFailure(FailureKind.network);
    return super.fetchTasks(mode);
  }

  @override
  Future<void> applySuggestion(TaskSuggestion suggestion) async {
    writes++;
    await gate?.future;
    await super.applySuggestion(suggestion);
    if (uncertain) {
      throw const RepositoryFailure(
        FailureKind.timeout,
        writeMayHaveCommitted: true,
      );
    }
  }
}

void main() {
  Future<void> open(WidgetTester t, _Tasks tasks) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          calendarRepositoryProvider.overrideWithValue(
            TaskCalendarRepository(tasks),
          ),
          appClockProvider.overrideWithValue(() => at(7)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                CalendarScreen(
                  mode: mode,
                  busyEntries: (r, start, end) =>
                      PersonalSchedule.fromRecords(r).occupied(start, end),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('Find free time'));
    await tap(t, find.text('Check availability'));
    await tap(t, find.text('Preview tasks'));
  }

  testWidgets(
    'FR-I04 preview, switching alternatives, cancel and dismissal never write',
    (t) async {
      final tasks = _Tasks(multiple: true);
      await open(t, tasks);
      expect(find.textContaining('18:30 UTC+00:00'), findsOneWidget);
      expect(find.textContaining('08:30 UTC+00:00'), findsOneWidget);
      await tap(t, find.byType(DropdownButtonFormField<int>));
      await tap(t, find.text('2. Walk').last);
      expect(find.text('Unscheduled'), findsOneWidget);
      expect(find.textContaining('08:25 UTC+00:00'), findsOneWidget);
      await tap(t, find.text('Cancel'));
      await tap(t, find.text('Preview tasks'));
      await t.tapAt(const Offset(2, 2));
      await t.pumpAndSettle();
      expect(tasks.writes, 0);
      expect((await tasks.fetchTasks(mode)).first.startsAt, at(18));
      await tap(t, find.text('Preview tasks'));
      await tap(t, find.byType(DropdownButtonFormField<int>));
      await tap(t, find.text('2. Walk').last);
      await tap(t, find.text('Confirm schedule'));
      final saved = await tasks.fetchTasks(mode);
      expect(tasks.writes, 1);
      expect(saved.first.startsAt, at(18));
      expect(saved.last.startsAt, at(8));
      expect(saved.last.endsAt, at(8, 25));
    },
  );

  testWidgets(
    'failed recheck, double confirmation and uncertain save never replay a move',
    (t) async {
      final tasks = _Tasks();
      await open(t, tasks);
      tasks.failRead = true;
      final button = find.text('Confirm move');
      await tap(t, button);
      expect(find.textContaining('Cannot reach'), findsOneWidget);
      expect(tasks.writes, 0);
      tasks
        ..failRead = false
        ..uncertain = true
        ..gate = Completer<void>();
      await t.ensureVisible(button);
      await t.pumpAndSettle();
      await t.tap(button);
      await t.tap(button);
      await t.pump();
      await t.pump();
      expect(tasks.writes, 1);
      tasks.gate!.complete();
      await t.pumpAndSettle();
      await tap(t, find.text('Check saved time'));
      expect(tasks.writes, 1);
      expect(find.text('Review suggestion'), findsNothing);
      final saved = (await tasks.fetchTasks(mode)).single;
      expect(saved.startsAt, at(8));
      expect(saved.endsAt, at(8, 30));
      expect(saved.dueDate, '2027-01-05');
    },
  );

  testWidgets('a task moved on another device cannot be overwritten', (
    t,
  ) async {
    final tasks = _Tasks();
    await open(t, tasks);
    await tasks.setPersonalSchedule(id: 'a', start: at(19), end: at(20));
    await tap(t, find.text('Confirm move'));
    expect(find.textContaining('task or schedule changed'), findsOneWidget);
    expect(find.text('Confirm move'), findsNothing);
    expect(tasks.writes, 0);
    expect((await tasks.fetchTasks(mode)).single.startsAt, at(19));
  });
}
