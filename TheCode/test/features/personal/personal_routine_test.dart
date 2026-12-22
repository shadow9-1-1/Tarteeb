import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/application/routine_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/personal/domain/personal_routine.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_checklist.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

class LostAcknowledgement extends InMemoryRoutineRepository {
  LostAcknowledgement() : super('alice');
  @override
  Future<WriteAcknowledgement> create(RoutineDocument document) async {
    await super.create(document);
    throw const RepositoryFailure(
      FailureKind.timeout,
      writeMayHaveCommitted: true,
    );
  }
}

void main() {
  const day = '2028-02-29';
  RoutineDocument routine({
    String owner = 'alice',
    RoutineType type = RoutineType.morning,
  }) => RoutineDocument(
    metadata: DocumentMetadata(id: 'a', ownerId: owner),
    type: type,
    title: '  Get ready  ',
    progressDate: day,
    steps: TaskChecklist(const [
      ChecklistItem(id: 'water', title: 'Drink water'),
      ChecklistItem(id: 'walk', title: 'Walk'),
    ]),
  );

  test(
    'FR-P11 validates all three Personal types and requires ordered steps',
    () {
      expect(AppRoutes.destination('/personal/routines'), '/personal/routines');
      expect(AppRoutes.destination('/campus/routines'), isNull);
      for (final type in RoutineType.values) {
        final value = routine(type: type);
        expect(value.title, 'Get ready');
        expect(value.type, type);
        expect(value.mode, TaskMode.personal);
      }
      final value = routine();
      for (final patch in <Map<String, Object?>>[
        {'mode': 'campus'},
        {'type': 'noon'},
        {'progressDate': '2027-02-29'},
        {'title': ' '},
        {'title': 'x' * 161},
        {'steps': const TaskChecklist.empty().toFields()},
        {
          'steps': {
            'order': ['water', 'water'],
            'items': value.steps.toFields()['items'],
          },
        },
        {
          'steps': {
            'order': ['water'],
            'items': {
              'water': {'title': '  ', 'completed': false},
            },
          },
        },
      ]) {
        expect(
          () => PlanningDocument.fromFields(value.metadata, value.kind, {
            ...value.fields,
            ...patch,
          }),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'new days and same-day restarts reuse steps without mutating the template',
    () {
      final value = routine().setStep(day, 'water', true);
      expect(value.stepsOn(day).completed, 1);
      expect(value.stepsOn('2028-03-01').completed, 0);
      final next = value.setStep('2028-03-01', 'walk', true);
      expect(next.steps.items.map((i) => i.isCompleted), [false, true]);
      expect(next.progressDate, '2028-03-01');
      expect(
        next.restart('2028-03-01').steps.sameItems(routine().steps.items),
        isTrue,
      );
      expect(value.steps.completed, 1);
      expect(value.setStep(day, 'water', false).steps.completed, 0);
      expect(() => value.setStep(day, 'missing', true), throwsFormatException);
    },
  );

  test('saves reconcile lost acknowledgements and reject stale edits and other owners', () async {
    final repo = LostAcknowledgement();
    var refreshes = 0;
    final actions = RoutineActions(repo, () => refreshes++);
    await actions.save(routine(), create: true);
    await actions.save(routine(), create: true);
    final loaded = (await repo.list(TaskMode.personal)).single;
    expect(await repo.list(TaskMode.campus), isEmpty);
    await actions.save(loaded.setStep(day, 'water', true), create: false);
    await expectLater(
      actions.save(loaded.setStep(day, 'walk', true), create: false),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.conflict,
        ),
      ),
    );
    await expectLater(
      actions.save(routine(owner: 'bob'), create: true),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.forbidden,
        ),
      ),
    );
    expect(refreshes, 3);
    expect((await repo.list(TaskMode.personal)).single.steps.completed, 1);
  });
}
