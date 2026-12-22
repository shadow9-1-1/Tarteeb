import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/domain/assignment_draft.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_actions.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  final now = DateTime.utc(2027);
  DocumentMetadata meta(String id) => DocumentMetadata(
    id: id,
    ownerId: 'alice',
    createdAt: now,
    updatedAt: now,
  );
  final course = CourseDocument(
    metadata: meta('c'),
    code: 'CS',
    title: 'Computing',
    term: 'Fall',
  );
  final steps = TaskChecklist(const [
    ChecklistItem(id: 'a', title: 'Same'),
    ChecklistItem(id: 'b', title: 'Same'),
  ]);
  TaskDocument draft(TaskChecklist subtasks) => AssignmentDraft(
    title: 'Report',
    dueDate: '2027-01-31',
    subtasks: subtasks,
  ).document(meta('report'), course);
  final original = draft(steps);

  test('assignment wire format is additive, linked and distinct from Personal checklists', () {
    const codec = DocumentCodecs.tasks;
    final fields = codec.toFirestore(original);
    expect(fields['subtasks'], steps.toFields());
    expect(fields, isNot(contains('checklist')));
    final restored = codec.fromFirestore('report', 'alice', fields);
    expect(sameAssignment(restored, original), isTrue);
    expect(restored.toDomain().isAssignment, isTrue);
    expect(restored.toDomain().copyWith(title: 'Revised').courseId, 'c');
    final legacy = draft(const TaskChecklist.empty());
    expect(legacy.fields, isNot(contains('subtasks')));
    expect(sameAssignment(restored, legacy), isFalse);
    for (final invalid in [
      {'courseId': null},
      {'mode': 'personal', 'courseId': null},
      {'checklist': steps.toFields()},
      {'subtasks': null},
      {
        'subtasks': {
          ...steps.toFields(),
          'order': ['b', 'b'],
        },
      },
    ]) {
      expect(
        () => codec.fromFirestore('report', 'alice', {...fields, ...invalid}),
        throwsFormatException,
      );
    }
  });

  test('stable steps toggle independently, retries are idempotent and preserve parent status', () async {
    final task = original.toDomain();
    final repo = InMemoryTaskRepository([task], clock: () => now);
    final revisions = <TaskMode>[];
    final actions = TaskActions(repo, revisions.add);
    final one = await actions.setChecklistItem(task, 'b', true);
    expect(one.checklist.items.first.isCompleted, isFalse);
    expect(one.checklist.items.last.isCompleted, isTrue);
    expect(
      (await actions.setChecklistItem(task, 'b', true)).checklist.completed,
      1,
    );
    final both = await actions.setChecklistItem(task, 'a', true);
    expect(both.status, TaskStatus.toDo);
    expect(both.checklist.completed, 2);
    final done = await actions.setStatus(task, TaskStatus.completed);
    expect(done.checklist.completed, 2);
    final reopened = await actions.setChecklistItem(task, 'b', false);
    expect(reopened.completedAt, now);
    expect(reopened.isCompleted, isTrue);
    expect(reopened.checklist.subtaskProgress, '1 of 2 subtasks complete');
    expect(revisions, everyElement(TaskMode.campus));
    await expectLater(
      repo.setChecklistItem(id: task.id, itemId: 'a', completed: true),
      throwsA(isA<RepositoryFailure>()),
    );
    await expectLater(
      actions.setChecklistItem(task, 'gone', true),
      throwsA(isA<RepositoryFailure>()),
    );
  });

  test('a stale edit cannot silently replace newer progress', () async {
    final task = original.toDomain();
    final repo = InMemoryTaskRepository([task]);
    await repo.setChecklistItem(
      mode: TaskMode.campus,
      id: task.id,
      itemId: 'b',
      completed: true,
    );
    final renamed = await repo.updateTask(task.copyWith(title: 'Revised'));
    expect(renamed.checklist.completed, 1);
    await expectLater(
      repo.updateTask(
        task.copyWith(checklist: const TaskChecklist.empty()),
        expectedChecklist: steps,
      ),
      throwsA(
        isA<RepositoryFailure>().having(
          (f) => f.kind,
          'kind',
          FailureKind.conflict,
        ),
      ),
    );
    expect(
      (await repo.fetchTasks(TaskMode.campus)).single.checklist.completed,
      1,
    );
  });
}
