import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/personal/application/habit_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_repository.dart';
import 'package:tarteeb/features/personal/domain/habit_schedule.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/navigation.dart';
import '../../app/task_flow_test.dart' as flow;

class ControlledHabits extends InMemoryHabitRepository {
  ControlledHabits() : super('alice');
  Completer<void>? gate;
  Object? error;
  int writes = 0;
  @override
  Future<WriteAcknowledgement> create(HabitDocument document) async {
    writes++;
    await gate?.future;
    if (error != null) throw error!;
    return super.create(document);
  }
}

class UncertainHabits extends InMemoryHabitRepository {
  UncertainHabits() : super('alice');
  bool blockRead = true;
  @override
  Future<WriteAcknowledgement> create(HabitDocument document) async {
    await super.create(document);
    throw const RepositoryFailure(
      FailureKind.unknown,
      writeMayHaveCommitted: true,
    );
  }

  @override
  Future<HabitDocument?> fetch(String id, TaskMode mode) async {
    if (blockRead) throw const RepositoryFailure(FailureKind.network);
    return super.fetch(id, mode);
  }
}

Future<void> mount(
  WidgetTester tester,
  InMemoryHabitRepository repo, {
  bool signedIn = true,
  ThemeMode theme = ThemeMode.light,
}) async {
  final navigation = testNavigation(
    auth: TestAuthSession(authenticated: signedIn),
  );
  await navigation.initialize();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        personalHabitRepositoryProvider.overrideWithValue(repo),
        appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 4, 6)),
      ],
      child: TarteebApp(
        navigation: navigation,
        initialLocation: '/personal/habits',
        demoAccessEnabled: true,
        themeMode: theme,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String label) async {
  await tester.pumpAndSettle();
  if (find.text(label).evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.text(label),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await tapVisible(tester, find.text(label).last);
}

Finder field(String label) => find.widgetWithText(TextFormField, label);
void main() {
  testWidgets(
    'uncertain acknowledgement checks the same habit without duplicating it',
    (tester) async {
      final repo = UncertainHabits();
      await mount(tester, repo);
      await tap(tester, 'Add habit');
      await tester.enterText(field('Habit title'), 'Saved once');
      await tap(tester, 'Create habit');
      expect(find.text('Check saved habit'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(field('Habit title')).enabled,
        isFalse,
      );
      expect((await repo.list(TaskMode.personal)).length, 1);
      repo.blockRead = false;
      await tap(tester, 'Check saved habit');
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Saved once'), findsOneWidget);
      expect((await repo.list(TaskMode.personal)).length, 1);
    },
  );

  testWidgets(
    'create selected weekdays, validate, restore, switch to daily and archive',
    (tester) async {
      final repo = InMemoryHabitRepository('alice');
      await mount(tester, repo);
      await tap(tester, 'Add habit');
      await tap(tester, 'Create habit');
      expect(find.text('Enter a habit title.'), findsOneWidget);
      await tester.enterText(field('Habit title'), 'Read a book');
      await tester.enterText(field('Reminder time'), '09:15');
      await tapVisible(tester, find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tap(tester, 'Selected weekdays');
      for (final label in weekdayLabels) {
        await tapVisible(tester, find.widgetWithText(FilterChip, label));
      }
      await tap(tester, 'Create habit');
      expect(find.text('Select at least one weekday.'), findsOneWidget);
      for (final label in ['Mon', 'Wed', 'Fri']) {
        await tapVisible(tester, find.widgetWithText(FilterChip, label));
      }
      await tester.enterText(field('Start date'), '2026-12-01');
      await tap(tester, 'Create habit');
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('3 days each week · Mon, Wed, Fri'), findsOneWidget);
      expect((await repo.list(TaskMode.personal)).single.reminderMinute, 555);
      await tap(tester, 'Next scheduled days');
      expect(find.text('2026-12-04 · Fri'), findsOneWidget);
      expect(find.text('2026-12-05 · Sat'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await mount(tester, repo);
      expect(find.text('Read a book'), findsOneWidget);
      await tap(tester, 'Edit habit');
      await tapVisible(tester, find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tap(tester, 'Daily');
      await tester.enterText(field('Reminder time'), '');
      await tap(tester, 'Save habit');
      expect(
        find.text('Daily · Mon, Tue, Wed, Thu, Fri, Sat, Sun'),
        findsOneWidget,
      );
      expect(find.text('No reminder time'), findsOneWidget);
      await tap(tester, 'Edit habit');
      await tap(tester, 'Archive habit');
      await tap(tester, 'Archive habit');
      expect(await repo.list(TaskMode.personal), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'pending disables duplicate writes; failure keeps draft and retry uses one ID',
    (tester) async {
      final repo = ControlledHabits()
        ..gate = Completer<void>()
        ..error = const RepositoryFailure(FailureKind.network);
      await mount(tester, repo);
      await tap(tester, 'Add habit');
      await tester.enterText(field('Habit title'), 'Walk');
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Create habit'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Create habit'));
      await tester.pump();
      expect(find.text('Saving habit…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create habit'),
            )
            .onPressed,
        isNull,
      );
      expect(repo.writes, 1);
      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Cannot reach the service'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(field('Habit title')).controller!.text,
        'Walk',
      );
      repo.error = null;
      await tap(tester, 'Create habit');
      expect(
        (await repo.list(TaskMode.personal)).single.metadata.id,
        'habit-1',
      );
    },
  );
  testWidgets('dirty cancel and guarded route; Campus has no habit controls', (
    tester,
  ) async {
    final repo = InMemoryHabitRepository('alice');
    await mount(tester, repo, signedIn: false);
    expect(find.text('Sign in to Tarteeb'), findsOneWidget);
    await tap(tester, 'Enter demo workspace');
    expect(
      flow.router(tester).routeInformationProvider.value.uri.path,
      '/personal/habits',
    );
    await tap(tester, 'Add habit');
    await tester.enterText(field('Habit title'), 'Unsaved');
    await tap(tester, 'Cancel');
    expect(find.text('Discard habit changes?'), findsOneWidget);
    await tap(tester, 'Keep editing');
    await tap(tester, 'Cancel');
    await tap(tester, 'Discard changes');
    expect(await repo.list(TaskMode.personal), isEmpty);
    flow.router(tester).go('/campus');
    await tester.pumpAndSettle();
    expect(find.text('Add habit'), findsNothing);
  });
  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('habit form fits narrow 3x text in $theme', (tester) async {
      flow.viewport(tester, const Size(320, 700), 3);
      await mount(tester, InMemoryHabitRepository('alice'), theme: theme);
      await tap(tester, 'Add habit');
      await tester.enterText(
        field('Habit title'),
        'A longer daily reading habit',
      );
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Create habit'),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Create habit');
      expect(find.text('A longer daily reading habit'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
