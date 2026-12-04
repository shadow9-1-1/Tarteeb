import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/application/habit_completion_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_completion_repository.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_repository.dart';
import 'package:tarteeb/features/personal/domain/habit_completion.dart';
import 'package:tarteeb/features/personal/presentation/habit_progress_control.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'habit_schedule_test.dart' show habit;

class ControlledProgress extends InMemoryHabitCompletionRepository {
  ControlledProgress(super.habits);
  Completer<void>? gate;
  Object? error;
  bool uncertain = false, failReads = false;
  int writes = 0;
  @override
  Future<List<HabitCompletion>> list(String habitId) async {
    if (failReads) throw const RepositoryFailure(FailureKind.network);
    return super.list(habitId);
  }

  @override
  Future<void> setCompleted(
    HabitDocument habit,
    String date,
    bool completed, {
    required DateTime now,
  }) async {
    writes++;
    await gate?.future;
    if (error != null) throw error!;
    await super.setCompleted(habit, date, completed, now: now);
    if (uncertain) {
      throw const RepositoryFailure(
        FailureKind.network,
        writeMayHaveCommitted: true,
      );
    }
  }
}

void main() {
  late InMemoryHabitRepository habits;
  late ControlledProgress repo;
  late HabitDocument h;
  setUp(() async {
    habits = InMemoryHabitRepository('alice');
    await habits.create(habit());
    h = (await habits.list(TaskMode.personal)).single;
    repo = ControlledProgress(habits);
  });
  Future<void> mount(
    WidgetTester tester, {
    DateTime? now,
    bool dashboard = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [habitCompletionRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: HabitProgressControl(
                  habit: h,
                  now: now ?? DateTime.utc(2026, 12, 4, 12),
                  allowDateSelection: !dashboard,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label).last);
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'dated completion, undo, reload and dashboard share saved progress',
    (tester) async {
      await mount(tester);
      expect(find.text('Current streak: 0 scheduled days'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '2026-12-02');
      await tester.pumpAndSettle();
      await tap(tester, 'Mark complete');
      expect(find.text('Completed on 2026-12-02'), findsOneWidget);
      expect(find.text('Current streak: 1 scheduled day'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '2026-12-04');
      await tester.pumpAndSettle();
      await tap(tester, 'Mark complete');
      expect(find.text('Current streak: 2 scheduled days'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await mount(tester, dashboard: true);
      expect(find.text('Completed on 2026-12-04'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      await tap(tester, 'Undo completion');
      expect(find.text('Current streak: 1 scheduled day'), findsOneWidget);
      expect((await repo.list('habit')).length, 2);
    },
  );
  testWidgets(
    'invalid, future, pre-start and unscheduled dates disable writes',
    (tester) async {
      await mount(tester);
      for (final date in [
        '2026-02-30',
        '2026-12-07',
        '2026-11-30',
        '2026-12-03',
      ]) {
        await tester.enterText(find.byType(TextFormField), date);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Mark complete'),
              )
              .onPressed,
          isNull,
        );
      }
      expect(repo.writes, 0);
    },
  );
  testWidgets(
    'pending prevents duplicate actions; failed writes retain selected date',
    (tester) async {
      repo.gate = Completer();
      await mount(tester);
      await tester.tap(find.text('Mark complete'));
      await tester.pump();
      expect(find.text('Saving completion…'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField)).enabled,
        false,
      );
      await tester.tap(find.text('Mark complete'));
      expect(repo.writes, 1);
      repo.error = const RepositoryFailure(FailureKind.network);
      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Not completed on 2026-12-04'), findsOneWidget);
      repo.error = null;
      repo.gate = null;
      await tap(tester, 'Mark complete');
      expect(find.text('Completed on 2026-12-04'), findsOneWidget);
    },
  );
  testWidgets(
    'uncertain write checks persisted state and retains one date record',
    (tester) async {
      repo.uncertain = true;
      await mount(tester);
      await tap(tester, 'Mark complete');
      expect(find.text('Check saved completion'), findsOneWidget);
      repo.failReads = true;
      await tap(tester, 'Check saved completion');
      expect(find.text('Check saved completion'), findsOneWidget);
      repo.failReads = false;
      await tap(tester, 'Check saved completion');
      expect(find.text('Completed on 2026-12-04'), findsOneWidget);
      expect(repo.writes, 1);
      expect((await repo.list('habit')).length, 1);
    },
  );
  testWidgets(
    'loading failure retries and local midnight expires an incomplete day',
    (tester) async {
      repo.failReads = true;
      await mount(tester);
      expect(find.text('Retry habit progress'), findsOneWidget);
      repo.failReads = false;
      await tap(tester, 'Retry habit progress');
      await repo.setCompleted(
        h,
        '2026-12-02',
        true,
        now: DateTime.utc(2026, 12, 4),
      );
      await tester.pumpWidget(const SizedBox());
      await mount(tester);
      expect(find.text('Current streak: 1 scheduled day'), findsOneWidget);
      await mount(tester, now: DateTime.utc(2026, 12, 5));
      expect(find.text('Current streak: 0 scheduled days'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
        '2026-12-05',
      );
    },
  );
  testWidgets(
    'account replacement discards a late write callback and old progress',
    (tester) async {
      final previous = repo;
      previous.gate = Completer<void>();
      await mount(tester);
      await tester.tap(find.text('Mark complete'));
      await tester.pump();
      final nextHabits = InMemoryHabitRepository('bob');
      await nextHabits.create(
        HabitDocument(
          metadata: DocumentMetadata(id: 'habit', ownerId: 'bob'),
          title: 'Bob habit',
          weekdays: [1, 3, 5],
          startDate: '2026-12-01',
          timeZone: 'UTC',
        ),
      );
      h = (await nextHabits.list(TaskMode.personal)).single;
      repo = ControlledProgress(nextHabits);
      await mount(tester);
      previous.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Not completed on 2026-12-04'), findsOneWidget);
      expect(find.text('Current streak: 0 scheduled days'), findsOneWidget);
      expect(await repo.list('habit'), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('completion controls fit a narrow layout at 3x text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(tester);
    await tap(tester, 'Mark complete');
    expect(tester.takeException(), isNull);
  });
}
