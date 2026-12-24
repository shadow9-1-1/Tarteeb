import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/personal/application/goal_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/personal/domain/personal_goal.dart';
import 'package:tarteeb/features/personal/presentation/goal_progress_view.dart';
import 'package:tarteeb/features/personal/presentation/personal_goals_screen.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_checklist.dart';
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

  @override
  Future<WriteAcknowledgement> update(GoalDocument document) async {
    await gate?.future;
    if (writeFails) throw const RepositoryFailure(FailureKind.network);
    return super.update(document);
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
  Future<void> preview(WidgetTester t, InMemoryGoalRepository repo) async {
    await t.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          appClockProvider.overrideWithValue(
            () => DateTime.utc(2028, 2, 29, 12),
          ),
          goalRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: GoalPreview())),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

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

  Future<ControlledGoals> seeded() async {
    final repo = ControlledGoals();
    await repo.create(
      GoalDocument(
        metadata: repo.newMetadata(),
        title: 'Race day',
        description: 'Prepare for the race',
        targetDate: '2028-02-28',
        milestones: TaskChecklist(const [
          ChecklistItem(id: 'a', title: 'Sign up', isCompleted: true),
          ChecklistItem(id: 'b', title: 'Train'),
          ChecklistItem(id: 'c', title: 'Run'),
        ]),
      ),
    );
    return repo;
  }

  void expectProgress(
    WidgetTester t,
    double? fraction, {
    bool preview = false,
  }) {
    final view = find.byWidgetPredicate(
      (w) => w is GoalProgressView && w.preview == preview,
    );
    expect(view, findsOneWidget);
    Finder inside(Finder child) => find.descendant(of: view, matching: child);
    final bar = inside(find.byType(LinearProgressIndicator));
    if (fraction == null) {
      expect(inside(find.text('No milestones yet')), findsOneWidget);
      expect(inside(find.textContaining('%')), findsNothing);
      expect(bar, findsNothing);
    } else {
      expect(inside(find.text('${(fraction * 100).round()}%')), findsOneWidget);
      expect(t.widget<LinearProgressIndicator>(bar).value, fraction);
    }
  }

  testWidgets(
    'FR-P09 preview, cancel, add and remove milestones including the last one',
    (t) async {
      final repo = await seeded();
      await mount(t, repo);
      expectProgress(t, 1 / 3);
      await tap(t, 'Edit goal');
      await tap(t, 'Remove milestone 1');
      expectProgress(t, 0, preview: true);
      await tap(t, 'Cancel');
      await tap(t, 'Discard changes');
      expectProgress(t, 1 / 3);
      await tap(t, 'Edit goal');
      await tap(t, 'Add milestone');
      await enter(t, 6, 'Recover');
      expectProgress(t, 0.25, preview: true);
      await tap(t, 'Save goal');
      expectProgress(t, 0.25);
      await tap(t, 'Edit goal');
      for (var i = 4; i >= 1; i--) {
        await tap(t, 'Remove milestone $i');
      }
      expectProgress(t, null, preview: true);
      await tap(t, 'Save goal');
      expectProgress(t, null);
      expect(find.text('Overdue · 2028-02-28'), findsOneWidget);
      await preview(t, repo);
      expectProgress(t, null);
      expect(find.text('Add a milestone to track progress.'), findsOneWidget);
    },
  );

  testWidgets(
    'FR-P09 dashboard switches to the next open goal without mixing milestone counts',
    (t) async {
      final repo = await seeded();
      final firstId = (await repo.list(TaskMode.personal)).single.metadata.id;
      await repo.create(
        GoalDocument(
          metadata: repo.newMetadata(),
          title: 'Second race',
          description: 'Plan the next race',
          targetDate: '2028-03-02',
          milestones: TaskChecklist(const [
            ChecklistItem(id: 'a', title: 'Sign up'),
            ChecklistItem(id: 'b', title: 'Run', isCompleted: true),
          ]),
        ),
      );
      await preview(t, repo);
      expect(find.text('2 open goals'), findsOneWidget);
      expectProgress(t, 1 / 3);
      await mount(t, repo);
      final first = find.byKey(ValueKey('goal-$firstId'));
      for (final label in ['Train', 'Run']) {
        await tapVisible(
          t,
          find.descendant(of: first, matching: find.text(label)),
        );
      }
      await preview(t, repo);
      expect(find.text('1 open goal'), findsOneWidget);
      expect(find.text('Second race'), findsOneWidget);
      expectProgress(t, 0.5);
    },
  );

  testWidgets(
    'FR-P09 failed or pending updates keep confirmed progress until retry',
    (t) async {
      final repo = await seeded();
      await mount(t, repo);
      repo.gate = Completer<void>();
      repo.writeFails = true;
      await tap(t, 'Train');
      expect(find.text('Saving milestone…'), findsOneWidget);
      expectProgress(t, 1 / 3);
      expect(
        t
            .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
            .onChanged,
        isNull,
      );
      repo.gate!.complete();
      await t.pumpAndSettle();
      expect(find.text('Reload goals'), findsOneWidget);
      expectProgress(t, 1 / 3);
      repo.writeFails = false;
      await tap(t, 'Train');
      expectProgress(t, 2 / 3);
      expect(find.text('Reload goals'), findsNothing);
      await tap(t, 'Run');
      expectProgress(t, 1);
      await preview(t, repo);
      expectProgress(t, 1);
      expect(find.text('All goals completed'), findsOneWidget);
      await mount(t, repo);
      await tap(t, 'Run');
      await preview(t, repo);
      expectProgress(t, 2 / 3);
      expect(find.text('Overdue · 2028-02-28'), findsOneWidget);
    },
  );

  testWidgets(
    'FR-P09 large text preserves the exact bar and accessible rounded label',
    (t) async {
      viewport(t, const Size(320, 700), 3);
      final repo = await seeded();
      final goal = (await repo.list(TaskMode.personal)).single;
      await t.pumpWidget(
        MaterialApp(home: Scaffold(body: GoalProgressView(goal.progress))),
      );
      expectProgress(t, 1 / 3);
      expect(
        t.getSemantics(find.bySemanticsLabel('Goal progress')).value,
        '33% · 1 of 3 milestones complete',
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Personal dashboard, create, complete, rename, remove and reopen preserve the surviving milestone',
    (t) async {
      final repo = ControlledGoals();
      await mount(t, repo, path: '/personal');
      await openTool(t, 'Goals');
      expect(find.textContaining('No goals yet'), findsOneWidget);
      await draft(t);
      await tap(t, 'Add milestone');
      await enter(t, 3, 'Order');
      await tap(t, 'Add milestone');
      await enter(t, 4, 'Finish');
      await tap(t, 'Save goal');
      expect(find.text('Due today · 2028-02-29'), findsOneWidget);
      expectProgress(t, 0);
      await tap(t, 'Finish');
      expectProgress(t, 0.5);
      expect(find.text('1 of 2 milestones complete'), findsOneWidget);
      final original = (await repo.list(TaskMode.personal)).single;
      await tap(t, 'Edit goal');
      await enter(t, 1, 'Read two novels');
      await enter(t, 2, '2028-02-28');
      await tap(t, 'Remove milestone 1');
      await enter(t, 3, 'Finish both');
      await tap(t, 'Save goal');
      expect(find.text('Completed · Target 2028-02-28'), findsOneWidget);
      expectProgress(t, 1);
      final saved = (await repo.list(TaskMode.personal)).single;
      expect(saved.metadata.id, original.metadata.id);
      expect(
        saved.milestones.items.single.id,
        original.milestones.items.last.id,
      );
      expect(saved.description, 'Read two novels');
      await tap(t, 'Finish both');
      await preview(t, repo);
      expect(find.text('Overdue · 2028-02-28'), findsOneWidget);
      expect(find.text('1 open goal'), findsOneWidget);
      expectProgress(t, 0);
      await mount(t, repo, path: '/campus');
      await t.pumpAndSettle();
      expect(find.byType(GoalProgressView), findsNothing);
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
