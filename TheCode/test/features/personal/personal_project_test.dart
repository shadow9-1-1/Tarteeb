import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/application/project_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/personal/domain/personal_project.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  const personal = TaskMode.personal;
  const campus = TaskMode.campus;
  DocumentMetadata meta(String id, [String owner = 'a']) =>
      DocumentMetadata(id: id, ownerId: owner);
  ProjectDocument project(
    String id, {
    bool archived = false,
    String owner = 'a',
  }) => ProjectDocument(
    metadata: meta(id, owner),
    title: '  $id  ',
    archived: archived,
  );

  test(
    'FR-P10 links are optional, typed, Personal only and survive conversion',
    () {
      final document = TaskDocument(
        metadata: meta('task'),
        title: 'Read',
        mode: personal,
        projectId: 'books',
      );
      final wire = DocumentCodecs.tasks.toFirestore(document);
      final restored = DocumentCodecs.tasks.fromFirestore(
        'task',
        'a',
        wire,
        hasPendingWrites: true,
      );
      expect(restored.toDomain().projectId, 'books');
      expect(restored.links.single, (kind: DocumentKind.project, id: 'books'));
      expect(
        TaskDocument(
          metadata: meta('old'),
          title: 'Legacy',
          mode: personal,
        ).toDomain().projectId,
        isNull,
      );
      for (final patch in [
        {'mode': 'campus'},
        {'projectId': 'a/b'},
        {'projectId': 1},
        {'projectId': ''},
      ]) {
        expect(
          () => PlanningDocument.fromFields(meta('bad'), DocumentKind.task, {
            ...document.fields,
            ...patch,
          }),
          throwsFormatException,
        );
      }
      expect(
        () => project('books').fields['title'] = 'x',
        throwsUnsupportedError,
      );
      expect(
        () => ProjectDocument(metadata: meta('empty'), title: '  '),
        throwsFormatException,
      );
      expect(
        () => PlanningDocument.fromFields(meta('bad'), DocumentKind.project, {
          ...project('books').fields,
          'mode': 'campus',
        }),
        throwsFormatException,
      );
      expect(AppRoutes.destination('/personal/projects'), '/personal/projects');
      expect(AppRoutes.destination('/campus/projects'), isNull);
    },
  );

  test('FR-P10 groups once by ID with empty projects, missing links, local midnight and timed deadlines', () {
    final now = DateTime.utc(2028, 2, 29, 22, 30);
    const task = Task(
      id: 't',
      title: 'Yesterday',
      mode: personal,
      dueDate: '2028-02-29',
      projectId: 'home',
    );
    final result = PersonalProjects(
      projects: [
        project('home'),
        project('books'),
        project('old', archived: true),
      ],
      tasks: [
        task,
        const Task(
          id: '2',
          title: 'Today',
          mode: personal,
          projectId: 'home',
          dueDate: '2028-03-01',
        ),
        Task(
          id: '3',
          title: 'Timed',
          mode: personal,
          projectId: 'home',
          dueAt: now.subtract(const Duration(seconds: 1)),
        ),
        const Task(
          id: '4',
          title: 'Done',
          mode: personal,
          projectId: 'home',
          isCompleted: true,
          dueDate: '2028-02-27',
        ),
        const Task(id: '5', title: 'Loose', mode: personal),
        const Task(
          id: '6',
          title: 'Archived parent',
          mode: personal,
          projectId: 'old',
        ),
        const Task(
          id: '7',
          title: 'Missing',
          mode: personal,
          projectId: 'missing',
        ),
        const Task(id: '8', title: 'Course', mode: campus),
      ],
      now: now,
      zone: 'Africa/Cairo',
    );
    expect(result.groups.map((g) => g.title), [
      'books',
      'home',
      'Unassigned tasks',
    ]);
    expect(result.groups.first.tasks, isEmpty);
    final home = result.groups[1];
    expect(home.tasks.map((t) => t.id), ['t', '3', '2', '4']);
    expect(home.overdue, 2);
    expect(home.completed, 1);
    expect(result.groups.last.tasks, hasLength(3));
    expect(
      result.groups.expand((g) => g.tasks).map((t) => t.id).toSet(),
      hasLength(7),
    );
    expect(
      PersonalProjects(
        projects: [project('home')],
        tasks: [task],
        now: now,
        zone: 'UTC',
      ).groups.single.overdue,
      0,
    );
  });

  test(
    'FR-P10 moves are scoped, idempotent and preserve independent task edits',
    () async {
      final original = Task(
        id: '1',
        title: 'Read',
        mode: personal,
        notes: 'Notes',
        dueDate: '2028-02-29',
        checklist: TaskChecklist(const [
          ChecklistItem(id: 'step', title: 'Step'),
        ]),
      );
      const other = Task(id: '2', title: 'Exam', mode: campus);
      final tasks = InMemoryTaskRepository([original, other]);
      final projects = InMemoryProjectRepository('a');
      final actions = ProjectActions(
        projects,
        tasks,
        onProjectsChanged: () {},
        onTasksChanged: () {},
      );
      final first = project('home'), second = project('books');
      await actions.save(first, create: true);
      await actions.save(second, create: true);
      Future<Task> read() async => (await tasks.fetchTasks(personal)).single;
      await tasks.setChecklistItem(id: '1', itemId: 'step', completed: true);
      await tasks.setTaskStatus(
        id: '1',
        mode: personal,
        status: TaskStatus.completed,
      );
      await actions.move(original, first);
      await actions.move(original, first);
      expect((await read()).isCompleted, isTrue);
      expect((await read()).checklist.completed, 1);
      expect((await read()).notes, 'Notes');
      final stale = await read();
      await actions.move(stale, second);
      await expectLater(
        actions.move(stale, null),
        throwsA(
          isA<RepositoryFailure>().having(
            (f) => f.kind,
            'kind',
            FailureKind.conflict,
          ),
        ),
      );
      await tasks.updateTask(stale.copyWith(title: 'Read more'));
      expect((await read()).projectId, 'books');
      await actions.move(await read(), null);
      expect((await read()).projectId, isNull);
      expect((await read()).dueDate, original.dueDate);
      await expectLater(
        actions.move(other, first),
        throwsA(isA<RepositoryFailure>()),
      );
      await expectLater(
        actions.move(original, project('private', owner: 'b')),
        throwsA(isA<RepositoryFailure>()),
      );
      await expectLater(
        actions.move(original, project('closed', archived: true)),
        throwsA(isA<RepositoryFailure>()),
      );
      expect((await tasks.fetchTasks(campus)).single, other);
    },
  );
}
