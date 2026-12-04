import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/domain/personal_day.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/application/task_actions.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

TaskChecklist checklist([bool done = false]) => TaskChecklist([
  ChecklistItem(id: 'first', title: 'First step', isCompleted: done),
  const ChecklistItem(id: 'second', title: 'Second step'),
]);

void main() {
  test('wire order is explicit, immutable and covers each item once', () {
    final fields = checklist().toFields();
    expect(() => (fields['order'] as List).clear(), throwsUnsupportedError);
    final reversed = TaskChecklist.fromFields({
      ...fields,
      'order': ['second', 'first'],
    });
    expect(reversed.items.map((item) => item.id), ['second', 'first']);
    for (final invalid in [
      {
        ...fields,
        'order': ['first', 'first'],
      },
      {
        ...fields,
        'order': ['first', 'missing'],
      },
      {
        ...fields,
        'order': ['first'],
      },
      {...fields, 'extra': true},
      {
        'items': {
          'a': {'title': 'A', 'completed': 'yes'},
        },
        'order': ['a'],
      },
      {
        'items': {
          'a': {'title': 'A', 'completed': false, 'extra': true},
        },
        'order': ['a'],
      },
      {
        'items': {
          'a/b': {'title': 'A', 'completed': false},
        },
        'order': ['a/b'],
      },
    ]) {
      expect(() => TaskChecklist.fromFields(invalid), throwsFormatException);
    }
  });
  test(
    'immutable validated checklist retains IDs and handles duplicate labels',
    () {
      final source = [
        const ChecklistItem(id: 'a', title: ' Same '),
        const ChecklistItem(id: 'b', title: 'Same'),
      ];
      final value = TaskChecklist(source);
      source.clear();
      expect(value.items.length, 2);
      expect(value.items.first.title, 'Same');
      expect(() => value.items.clear(), throwsUnsupportedError);
      expect(
        () =>
            ((value.toFields()['items'] as Map).values.first as Map)['title'] =
                'other',
        throwsUnsupportedError,
      );
      for (final invalid in [
        [const ChecklistItem(id: 'bad/id', title: 'Valid')],
        [const ChecklistItem(id: 'a', title: ' ')],
        [ChecklistItem(id: 'a', title: 'x' * 161)],
        [
          const ChecklistItem(id: 'same', title: 'A'),
          const ChecklistItem(id: 'same', title: 'B'),
        ],
        [
          for (var i = 0; i <= TaskChecklist.maxItems; i++)
            ChecklistItem(id: '$i', title: 'Step'),
        ],
      ]) {
        expect(() => TaskChecklist(invalid), throwsFormatException);
      }
      expect(
        TaskChecklist([
          for (var i = 0; i < TaskChecklist.maxItems; i++)
            ChecklistItem(id: '$i', title: 'Step'),
        ]).items.length,
        TaskChecklist.maxItems,
      );
    },
  );

  test('additive codec reads legacy tasks, round trips checklist and rejects malformed/Campus data', () {
    final now = DateTime.utc(2026, 12, 4);
    final metadata = DocumentMetadata(
      id: 'task',
      ownerId: 'alice',
      createdAt: now,
      updatedAt: now,
    );
    final task = TaskDocument(
      metadata: metadata,
      mode: TaskMode.personal,
      title: 'Dated checklist',
      dueDate: '2026-12-04',
      checklist: checklist(true),
    );
    final wire = DocumentCodecs.tasks.toFirestore(task);
    final decoded = DocumentCodecs.tasks.fromFirestore('task', 'alice', wire);
    expect(
      decoded.toDomain().checklist.progressLabel,
      '1 of 2 checklist items complete',
    );
    expect(DocumentCodecs.tasks.toFirestore(decoded), wire);
    final legacy = {...wire}..remove('checklist');
    expect(
      DocumentCodecs.tasks
          .fromFirestore('task', 'alice', legacy)
          .checklist
          .items,
      isEmpty,
    );
    for (final patch in [
      {'mode': 'campus'},
      {'checklist': null},
      {'checklist': 'bad'},
      {
        'checklist': [
          {'id': 'a', 'title': 'A', 'completed': 'true'},
        ],
      },
      {
        'checklist': [
          {'id': 'a', 'title': 'A', 'completed': false, 'extra': true},
        ],
      },
    ]) {
      expect(
        () => DocumentCodecs.tasks.fromFirestore('task', 'alice', {
          ...wire,
          ...patch,
        }),
        throwsFormatException,
      );
    }
    final day = PersonalDayCalculator.compute(
      PlanningRecords(
        ownerId: 'alice',
        timeZone: 'Africa/Cairo',
        tasks: [task],
      ),
      DateTime.utc(2026, 12, 3, 22),
    );
    expect(day.tasks.single.checklist.completed, 1);
    final next = PersonalDayCalculator.compute(
      PlanningRecords(
        ownerId: 'alice',
        timeZone: 'Africa/Cairo',
        tasks: [task],
      ),
      DateTime.utc(2026, 12, 4, 22),
    );
    expect(next.overdue.single.checklist.completed, 1);
  });

  test('Personal create, item completion/reopen, edit/remove, date changes and delete', () async {
    final repository = InMemoryTaskRepository([]);
    final changed = <TaskMode>[];
    final actions = TaskActions(repository, changed.add);
    final original = await actions.save(
      mode: TaskMode.personal,
      title: 'Shopping',
      notes: '',
      priority: TaskPriority.normal,
      status: TaskStatus.toDo,
      dueDate: '2024-02-29',
      checklist: checklist(),
    );
    final done = await actions.setChecklistItem(original, 'first', true);
    expect(done.status, TaskStatus.toDo);
    expect(done.checklist.completed, 1);
    expect(
      (await actions.setChecklistItem(
        original,
        'first',
        true,
      )).checklist.completed,
      1,
    );
    final reopened = await actions.setChecklistItem(done, 'first', false);
    expect(reopened.checklist.completed, 0);
    final edited = await actions.save(
      mode: TaskMode.personal,
      original: reopened,
      title: 'Shop',
      notes: 'Notes',
      priority: TaskPriority.high,
      status: TaskStatus.inProgress,
      dueDate: '2026-12-05',
      dueDateChanged: true,
      checklist: TaskChecklist([
        reopened.checklist.items.first.copyWith(title: 'Renamed'),
      ]),
    );
    expect(edited.dueDate, '2026-12-05');
    expect(edited.checklist.items.single.id, 'first');
    final empty = await actions.save(
      mode: TaskMode.personal,
      original: edited,
      title: edited.title,
      notes: edited.notes,
      priority: edited.priority,
      status: edited.status,
      dueDateChanged: true,
      checklist: const TaskChecklist.empty(),
    );
    expect(empty.dueDate, isNull);
    expect(empty.checklist.items, isEmpty);
    await actions.delete(empty);
    expect(await repository.fetchTasks(TaskMode.personal), isEmpty);
    expect(changed.toSet(), {TaskMode.personal});
  });

  test('stale edits preserve latest checklist; structural conflicts do not overwrite data', () async {
    final repository = InMemoryTaskRepository([]);
    final task = await repository.createTask(
      mode: TaskMode.personal,
      title: 'Original',
      checklist: checklist(),
    );
    await repository.setChecklistItem(
      id: task.id,
      itemId: 'first',
      completed: true,
    );
    final changed = await repository.updateTask(
      task.copyWith(title: 'Edited title'),
    );
    expect(changed.checklist.completed, 1);
    final draft = task.copyWith(
      title: 'Must not save',
      checklist: TaskChecklist([task.checklist.items.first]),
    );
    await expectLater(
      repository.updateTask(draft, expectedChecklist: task.checklist),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.conflict,
        ),
      ),
    );
    expect(
      (await repository.fetchTasks(TaskMode.personal)).single.title,
      'Edited title',
    );
    final saved = await repository.updateTask(
      changed.copyWith(checklist: const TaskChecklist.empty()),
      expectedChecklist: changed.checklist,
    );
    expect(
      (await repository.updateTask(
        saved,
        expectedChecklist: changed.checklist,
      )).checklist.items,
      isEmpty,
    );
    await expectLater(
      repository.setChecklistItem(
        id: task.id,
        itemId: 'first',
        completed: true,
      ),
      throwsA(isA<RepositoryFailure>()),
    );
  });

  test('wrong-mode, missing tasks, invalid dates and Campus checklist creation are rejected', () async {
    final repository = InMemoryTaskRepository([]);
    final campus = await repository.createTask(
      mode: TaskMode.campus,
      title: 'Campus',
    );
    for (final id in [campus.id, 'missing']) {
      await expectLater(
        repository.setChecklistItem(id: id, itemId: 'first', completed: true),
        throwsA(isA<RepositoryFailure>()),
      );
    }
    await expectLater(
      repository.createTask(
        mode: TaskMode.campus,
        title: 'Bad',
        checklist: checklist(),
      ),
      throwsA(isA<RepositoryFailure>()),
    );
    await expectLater(
      repository.createTask(
        mode: TaskMode.personal,
        title: 'Bad',
        dueDate: '2026-02-29',
        checklist: checklist(),
      ),
      throwsArgumentError,
    );
    expect(await repository.fetchTasks(TaskMode.personal), isEmpty);
  });
}
