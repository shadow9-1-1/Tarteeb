import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/field_validation.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_actions.dart';
import 'package:tarteeb/features/shared/tasks/application/task_editor_view_model.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  test(
    'attributes normalize optional values and own an immutable tag snapshot',
    () {
      final tags = [' reading ', 'travel, plans', 'العربية'];
      final attributes = TaskAttributes(
        category: ' Study ',
        tags: tags,
        estimatedMinutes: 45,
      );
      tags.clear();
      expect(attributes.category, 'Study');
      expect(attributes.tags, ['reading', 'travel, plans', 'العربية']);
      expect(attributes.estimatedMinutes, 45);
      expect(() => attributes.tags.add('oops'), throwsUnsupportedError);
      expect(TaskAttributes(category: '  ').category, isNull);
      expect(const TaskAttributes.empty().estimatedMinutes, isNull);
    },
  );

  test('category, tag and estimate limits reject invalid values at domain boundary', () {
    expect(() => TaskAttributes(category: 'x' * 81), throwsFormatException);
    for (final tags in [
      [''],
      ['   '],
      ['x' * 33],
      ['x', ' x '],
      List.generate(11, (i) => '$i'),
    ]) {
      expect(() => TaskAttributes(tags: tags), throwsFormatException);
    }
    for (final minutes in [-1, 0, 1441]) {
      expect(
        () => TaskAttributes(estimatedMinutes: minutes),
        throwsFormatException,
      );
    }
    for (final value in [
      '0',
      '-1',
      '1441',
      '1.5',
      'abc',
      '+2',
      '1e2',
      '999999999999999999999999',
    ]) {
      expect(validateEstimatedMinutes(value), isNotNull, reason: value);
    }
    for (final value in ['', '  ', '1', '1440', ' 45 ']) {
      expect(validateEstimatedMinutes(value), isNull);
    }
    final valid = TaskAttributes(
      category: 'x' * 80,
      tags: List.generate(10, (i) => '$i${'x' * 31}'),
      estimatedMinutes: 1440,
    );
    expect(valid.tags, hasLength(10));
  });

  test('view model validates all fields together; effort is independent of interval', () {
    const model = TaskEditorViewModel();
    final invalid = model.validate(
      title: 'Task',
      notes: 'x' * 10001,
      dueDate: '',
      category: 'x' * 81,
      tags: ['a', 'a'],
      estimatedMinutes: '1.5',
      schedule: {
        IntervalField.startDate: '2026-12-08',
        IntervalField.startTime: '10:00',
        IntervalField.endDate: '2026-12-08',
        IntervalField.endTime: '09:00',
      },
    );
    expect(
      invalid.errors.keys,
      containsAll([
        TaskEditorField.notes,
        TaskEditorField.category,
        TaskEditorField.tags,
        TaskEditorField.estimatedMinutes,
        TaskEditorField.endTime,
      ]),
    );
    final valid = model.validate(
      title: 'Task',
      notes: 'Description',
      dueDate: '',
      estimatedMinutes: '120',
      schedule: {
        IntervalField.startDate: '2026-12-08',
        IntervalField.startTime: '10:00',
        IntervalField.endDate: '2026-12-08',
        IntervalField.endTime: '10:30',
      },
    );
    expect(valid.isValid, isTrue);
    expect(valid.interval.end!.difference(valid.interval.start!).inMinutes, 30);
  });

  for (final mode in TaskMode.values) {
    test(
      '${mode.name} repository and actions retain, edit and explicitly clear extended fields',
      () async {
        final repository = InMemoryTaskRepository([]);
        final revisions = <TaskMode>[];
        final actions = TaskActions(repository, revisions.add);
        var task = await actions.save(
          mode: mode,
          title: 'Task',
          notes: ' Description ',
          priority: TaskPriority.normal,
          status: TaskStatus.toDo,
          startsAt: DateTime.utc(2026, 12, 8, 10),
          endsAt: DateTime.utc(2026, 12, 8, 11),
          attributes: TaskAttributes(
            category: 'Study',
            tags: ['one', 'two'],
            estimatedMinutes: 45,
          ),
        );
        expect(task.description, 'Description');
        expect(task.tags, ['one', 'two']);
        expect(
          await repository.fetchTasks(
            mode == TaskMode.campus ? TaskMode.personal : TaskMode.campus,
          ),
          isEmpty,
        );
        task = await actions.setStatus(task, TaskStatus.completed);
        expect(task.category, 'Study');
        expect(task.estimatedMinutes, 45);
        if (mode == TaskMode.personal) {
          task = await actions.schedule(
            task,
            DateTime.utc(2026, 12, 9, 10),
            DateTime.utc(2026, 12, 9, 11),
          );
          expect(task.tags, ['one', 'two']);
        }
        task = await actions.save(
          mode: mode,
          original: task,
          title: 'Renamed',
          notes: task.notes,
          priority: task.priority,
          status: task.status,
        );
        expect(task.category, 'Study');
        expect(task.estimatedMinutes, 45);
        final start = task.startsAt;
        task = await actions.save(
          mode: mode,
          original: task,
          title: task.title,
          notes: '',
          priority: task.priority,
          status: task.status,
          attributes: const TaskAttributes.empty(),
        );
        expect(task.description, isEmpty);
        expect(task.category, isNull);
        expect(task.tags, isEmpty);
        expect(task.estimatedMinutes, isNull);
        expect(task.startsAt, start);
        expect(revisions.every((value) => value == mode), isTrue);
      },
    );
  }

  test('Firestore codec restores extended attributes into the task domain', () {
    final now = DateTime.utc(2026, 12, 8);
    final document = TaskDocument(
      metadata: DocumentMetadata(
        id: 'task',
        ownerId: 'alice',
        createdAt: now,
        updatedAt: now,
      ),
      mode: TaskMode.campus,
      title: 'Task',
      notes: 'Description',
      category: 'Study',
      tags: ['exam'],
      estimatedMinutes: 50,
      startsAt: now,
      endsAt: now.add(const Duration(hours: 1)),
    );
    final wire = DocumentCodecs.tasks.toFirestore(document);
    final restored = DocumentCodecs.tasks
        .fromFirestore('task', 'alice', wire)
        .toDomain();
    expect(restored.description, 'Description');
    expect(restored.category, 'Study');
    expect(restored.tags, ['exam']);
    expect(restored.estimatedMinutes, 50);
    expect(restored.startsAt, now);
    expect(restored.endsAt, now.add(const Duration(hours: 1)));
    final legacy = DocumentCodecs.tasks.fromFirestore('task', 'alice', {
      ...wire,
      'category': null,
      'tags': <String>[],
      'estimatedMinutes': null,
    }).toDomain();
    expect(legacy.category, isNull);
    expect(legacy.tags, isEmpty);
    expect(legacy.estimatedMinutes, isNull);
  });
}
