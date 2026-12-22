import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/application/goal_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/personal/domain/personal_goal.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_checklist.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

class LostAcknowledgement extends InMemoryGoalRepository {
  LostAcknowledgement() : super('alice');
  @override
  Future<WriteAcknowledgement> create(GoalDocument document) async {
    await super.create(document);
    throw const RepositoryFailure(
      FailureKind.timeout,
      writeMayHaveCommitted: true,
    );
  }
}

void main() {
  GoalDocument goal(
    String id, {
    String date = '2028-02-29',
    bool empty = false,
  }) => GoalDocument(
    metadata: DocumentMetadata(id: id, ownerId: 'alice'),
    title: '  Run a race  ',
    description: ' Train for a 5K ',
    targetDate: date,
    milestones: TaskChecklist([
      if (!empty) const ChecklistItem(id: 'sign-up', title: 'Register'),
    ]),
  );

  test(
    'FR-P09 uses the exact fraction and rounds only the displayed percentage',
    () {
      for (var total = 1; total <= TaskChecklist.maxItems; total++) {
        for (var done = 0; done <= total; done++) {
          final progress = GoalProgress(
            TaskChecklist([
              for (var index = 0; index < total; index++)
                ChecklistItem(
                  id: 'm$index',
                  title: 'Step',
                  isCompleted: index < done,
                ),
            ]),
          );
          expect(progress.completed, done);
          expect(progress.total, total);
          expect(progress.fraction, done / total);
          expect(progress.percent, (done / total * 100).round());
          expect(progress.isComplete, done == total);
        }
      }
    },
  );

  test('FR-P09 distinguishes no milestones from zero completed and ignores target dates', () {
    final empty = goal('a', empty: true).progress;
    expect(empty.fraction, isNull);
    expect(empty.percent, isNull);
    expect(empty.isComplete, isFalse);
    for (final date in ['2028-02-28', '2028-02-29', '2028-03-01']) {
      final value = goal('a', date: date);
      final done = value.setCompleted('sign-up', true);
      expect(value.progress.fraction, 0);
      expect(value.progress.percent, 0);
      expect(done.progress.percent, 100);
      expect(done.setCompleted('sign-up', false).progress.percent, 0);
      expect(done.fields.containsKey('progress'), isFalse);
    }
  });

  test('dates are real calendar days and milestones require an ordered ID and explicit completion', () {
    final value = goal('one');
    expect(value.title, 'Run a race');
    expect(value.description, 'Train for a 5K');
    expect(value.mode, TaskMode.personal);
    for (final patch in [
      {'mode': 'campus'},
      {'title': '  '},
      {'description': '  '},
      {'targetDate': '2027-02-29'},
      {'targetDate': '2028-02-29T23:00:00Z'},
      {
        'milestones': {
          'order': ['a'],
          'items': {
            'a': {'title': 'A'},
          },
        },
      },
      {
        'milestones': {
          'order': ['a'],
          'items': {
            'b': {'title': 'A', 'completed': false},
          },
        },
      },
      {
        'milestones': {
          'order': ['a'],
          'items': {
            'a': {'title': 'A', 'completed': 'yes'},
          },
        },
      },
    ]) {
      expect(
        () => PlanningDocument.fromFields(value.metadata, DocumentKind.goal, {
          ...value.fields,
          ...patch,
        }),
        throwsFormatException,
      );
    }
    expect(AppRoutes.destination('/personal/goals'), '/personal/goals');
    expect(AppRoutes.destination('/campus/goals'), isNull);
  });

  test('open goals sort by target day with stable ties and never complete vacuously', () {
    final empty = goal('a', empty: true);
    expect(empty.isComplete, isFalse);
    expect(empty.milestoneLabel, 'No milestones yet');
    expect(empty.targetLabel('2028-02-28'), 'Target 2028-02-29');
    expect(empty.targetLabel('2028-02-29'), 'Due today · 2028-02-29');
    expect(empty.targetLabel('2028-03-01'), 'Overdue · 2028-02-29');
    final complete = goal(
      'c',
      date: '2027-01-01',
    ).setCompleted('sign-up', true);
    expect(complete.targetLabel('2028-03-01'), 'Completed · Target 2027-01-01');
    final items = [complete, goal('b'), empty, goal('d', date: '2028-01-01')]
      ..sort(compareGoals);
    expect(items.map((g) => g.metadata.id), ['d', 'a', 'b', 'c']);
  });

  test('same milestone ID on two goals stays isolated, stale changes fail, undo persists', () async {
    final repository = InMemoryGoalRepository('alice');
    final actions = GoalActions(repository, () {});
    for (final id in ['one', 'two']) {
      await actions.save(goal(id), create: true);
    }
    Future<GoalDocument> fetch(String id) async =>
        (await repository.fetch(id, TaskMode.personal))!;
    final old = await fetch('one');
    expect(() => old.setCompleted('missing', true), throwsFormatException);
    await actions.save(old.setCompleted('sign-up', true), create: false);
    expect((await fetch('one')).isComplete, isTrue);
    expect((await fetch('two')).isComplete, isFalse);
    await expectLater(
      actions.save(old, create: false),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.conflict,
        ),
      ),
    );
    final saved = await fetch('one');
    await actions.save(saved.setCompleted('sign-up', false), create: false);
    expect((await fetch('one')).isComplete, isFalse);
    expect(await repository.list(TaskMode.campus), isEmpty);
    await expectLater(
      GoalActions(InMemoryGoalRepository('bob'), () {}).save(old, create: true),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.forbidden,
        ),
      ),
    );
  });

  test('lost acknowledgement only reconciles identical saved goals', () async {
    final repository = LostAcknowledgement();
    var refreshes = 0;
    final actions = GoalActions(repository, () => refreshes++);
    await actions.save(goal('one'), create: true);
    await actions.save(goal('one'), create: true);
    await expectLater(
      actions.save(goal('one', date: '2030-01-01'), create: true),
      throwsA(isA<RepositoryFailure>()),
    );
    expect(refreshes, 2);
    expect(
      (await repository.list(TaskMode.personal)).single.targetDate,
      '2028-02-29',
    );
  });
}
