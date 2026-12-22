import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/personal/application/goal_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' show router, viewport;
import '../../support/navigation.dart';

class ControlledGoals extends InMemoryGoalRepository {
  ControlledGoals() : super('alice');
  bool readFails = false, writeFails = false;
  int writes = 0;
  Completer<void>? gate;

  @override
  Future<List<GoalDocument>> list(TaskMode mode) async {
    if (readFails) throw const RepositoryFailure(FailureKind.network);
    return super.list(mode);
  }

  @override
  Future<WriteAcknowledgement> create(GoalDocument document) async {
    writes++;
    await gate?.future;
    if (writeFails) throw const RepositoryFailure(FailureKind.network);
    return super.create(document);
  }
}

Future<void> mount(
  WidgetTester tester,
  InMemoryGoalRepository repository, {
  String path = '/personal/goals',
}) async {
  final navigation = testNavigation(auth: TestAuthSession(authenticated: true));
  await navigation.initialize();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appClockProvider.overrideWithValue(() => DateTime.utc(2028, 2, 29, 12)),
        taskRepositoryProvider.overrideWithValue(InMemoryTaskRepository([])),
        goalRepositoryProvider.overrideWithValue(repository),
      ],
      child: TarteebApp(
        navigation: navigation,
        initialLocation: path,
        demoAccessEnabled: true,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  Future<void> tap(WidgetTester t, String label) =>
      tapVisible(t, find.text(label).last);
  Future<void> enter(WidgetTester t, int index, String value) async {
    final field = find.byType(TextFormField).at(index);
    await t.ensureVisible(field);
    await t.enterText(field, value);
    await t.pumpAndSettle();
  }

  Future<void> draft(WidgetTester t) async {
    await tap(t, 'Add goal');
    await enter(t, 0, '  Read  ');
    await enter(t, 1, 'Read a novel');
    await enter(t, 2, '2028-02-29');
  }

  testWidgets(
    'Personal dashboard, create, complete, rename, remove and reopen preserve the surviving milestone',
    (t) async {
      final repo = ControlledGoals();
      await mount(t, repo, path: '/personal');
      await tap(t, 'Goals');
      expect(find.textContaining('No goals yet'), findsOneWidget);
      await draft(t);
      await tap(t, 'Add milestone');
      await enter(t, 3, 'Order');
      await tap(t, 'Add milestone');
      await enter(t, 4, 'Finish');
      await tap(t, 'Save goal');
      expect(find.text('Due today · 2028-02-29'), findsOneWidget);
      await tap(t, 'Finish');
      expect(find.text('1 of 2 milestones complete'), findsOneWidget);
      final original = (await repo.list(TaskMode.personal)).single;
      await tap(t, 'Edit goal');
      await enter(t, 1, 'Read two novels');
      await enter(t, 2, '2028-02-28');
      await tap(t, 'Remove milestone 1');
      await enter(t, 3, 'Finish both');
      await tap(t, 'Save goal');
      expect(find.text('Completed · Target 2028-02-28'), findsOneWidget);
      final saved = (await repo.list(TaskMode.personal)).single;
      expect(saved.metadata.id, original.metadata.id);
      expect(
        saved.milestones.items.single.id,
        original.milestones.items.last.id,
      );
      expect(saved.description, 'Read two novels');
      await tap(t, 'Finish both');
      await tap(t, 'Personal dashboard');
      expect(find.text('Overdue · 2028-02-28'), findsOneWidget);
      expect(find.text('1 open goal'), findsOneWidget);
      router(t).go('/campus');
      await t.pumpAndSettle();
      expect(find.text('Goals'), findsNothing);
      expect(find.text('Read two novels'), findsNothing);
      router(t).go('/personal/goals');
      await t.pumpAndSettle();
      expect(find.text('Read two novels'), findsOneWidget);
      expect(
        t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
    },
  );

  testWidgets(
    'invalid or discarded changes never write, even at large text size',
    (t) async {
      viewport(t, const Size(320, 700), 3);
      final repo = ControlledGoals();
      await mount(t, repo);
      await t.scrollUntilVisible(
        find.text('Add goal'),
        280,
        scrollable: find.byType(Scrollable).last,
      );
      await tap(t, 'Add goal');
      await enter(t, 0, '  ');
      await enter(t, 2, '2027-02-29');
      await tap(t, 'Add milestone');
      await tap(t, 'Save goal');
      for (final error in [
        'Enter a goal title.',
        'Enter a description.',
        'Enter a valid date as YYYY-MM-DD.',
        'Enter a milestone title.',
      ]) {
        expect(find.text(error), findsOneWidget);
      }
      await tap(t, 'Cancel');
      await tap(t, 'Keep editing');
      expect(find.text('2027-02-29'), findsOneWidget);
      await tap(t, 'Cancel');
      await tap(t, 'Discard changes');
      expect(repo.writes, 0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'load retry and pending save protect a zero-milestone draft from double submission',
    (t) async {
      final repo = ControlledGoals()..readFails = true;
      await mount(t, repo);
      expect(find.textContaining('No goals yet'), findsNothing);
      repo.readFails = false;
      await tap(t, 'Retry goals');
      await draft(t);
      repo.gate = Completer<void>();
      repo.writeFails = true;
      await tap(t, 'Save goal');
      expect(find.text('Saving…'), findsOneWidget);
      await tap(t, 'Saving…');
      expect(repo.writes, 1);
      repo.gate!.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('Reconnect and try again'), findsOneWidget);
      expect(find.text('Read a novel'), findsOneWidget);
      repo.writeFails = false;
      await tap(t, 'Save goal');
      expect(find.text('No milestones yet'), findsOneWidget);
      expect((await repo.list(TaskMode.personal)).single.title, 'Read');
    },
  );
}
