import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/personal/application/project_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' show router, viewport;
import '../../support/navigation.dart';

class ControlledProjects extends InMemoryProjectRepository {
  ControlledProjects() : super('alice');
  bool fail = false;
  @override
  Future<List<ProjectDocument>> list(TaskMode mode) async {
    if (fail) throw const RepositoryFailure(FailureKind.network);
    return super.list(mode);
  }
}

class ControlledTasks extends InMemoryTaskRepository {
  ControlledTasks()
    : super(const [
        Task(
          id: '1',
          title: 'Paint',
          mode: TaskMode.personal,
          dueDate: '2028-02-28',
        ),
        Task(
          id: '2',
          title: 'Shop',
          mode: TaskMode.personal,
          isCompleted: true,
        ),
        Task(id: '3', title: 'Campus only', mode: TaskMode.campus),
      ]);
  Completer<void>? gate;
  bool fail = false;
  int moves = 0;
  @override
  Future<Task> setPersonalProject({
    required String id,
    required String? expectedProjectId,
    required String? projectId,
  }) async {
    moves++;
    await gate?.future;
    if (fail) throw const RepositoryFailure(FailureKind.network);
    return super.setPersonalProject(
      id: id,
      expectedProjectId: expectedProjectId,
      projectId: projectId,
    );
  }
}

void main() {
  late ControlledTasks tasks;
  late ControlledProjects projects;
  setUp(() {
    tasks = ControlledTasks();
    projects = ControlledProjects();
  });
  Future<void> mount(
    WidgetTester t, {
    String path = '/personal/projects',
  }) async {
    final navigation = testNavigation(
      auth: TestAuthSession(authenticated: true),
    );
    await navigation.initialize();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          appClockProvider.overrideWithValue(() => DateTime.utc(2028, 2, 29)),
          taskRepositoryProvider.overrideWithValue(tasks),
          projectRepositoryProvider.overrideWithValue(projects),
        ],
        child: TarteebApp(
          navigation: navigation,
          initialLocation: path,
          demoAccessEnabled: true,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) =>
      tapVisible(t, find.text(label).last);
  Future<void> name(WidgetTester t, String title) async {
    await t.enterText(find.byType(TextFormField).first, title);
    await tap(
      t,
      find.text('Edit Project').evaluate().isEmpty
          ? 'Add Project'
          : 'Save changes',
    );
  }

  Future<void> move(WidgetTester t, String id, String project) async {
    await tapVisible(t, find.byKey(ValueKey('assign-$id')));
    await tapVisible(
      t,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(project),
      ),
    );
    await tap(t, 'Save changes');
  }

  Future<void> go(WidgetTester t, String path) async {
    router(t).go(path);
    await t.pumpAndSettle();
  }

  testWidgets(
    'FR-P10 group two tasks, rename, move and unassign from task details across navigation',
    (t) async {
      viewport(t, const Size(600, 1500));
      await mount(t, path: '/personal');
      await tapVisible(t, find.byTooltip('Projects'));
      expect(find.textContaining('No projects yet'), findsOneWidget);
      expect(find.text('Campus only'), findsNothing);
      await tap(t, 'Add project');
      await name(t, '   ');
      expect(find.text('Enter a project title.'), findsOneWidget);
      await name(t, '  Home  ');
      expect(find.text('Home'), findsOneWidget);
      await move(t, '1', 'Home');
      await move(t, '2', 'Home');
      expect(find.text('1 of 2 complete · 1 overdue'), findsOneWidget);
      expect(find.text('Unassigned tasks'), findsNothing);
      await tap(t, 'Edit Project');
      await name(t, 'House');
      expect(find.text('1 of 2 complete · 1 overdue'), findsOneWidget);
      await tap(t, 'Add project');
      await name(t, 'HOUSE');
      expect(find.textContaining('already have a project'), findsOneWidget);
      await name(t, 'Garden');
      await move(t, '1', 'Garden');
      expect(find.text('Garden'), findsOneWidget);
      expect(find.text('House'), findsOneWidget);
      expect(find.text('0 of 1 complete · 1 overdue'), findsOneWidget);
      expect(find.text('1 of 1 complete · 0 overdue'), findsOneWidget);
      await go(t, '/personal/tasks');
      await tap(t, 'All dates');
      await tap(t, 'Paint');
      expect(find.text('Project · Garden'), findsOneWidget);
      await move(t, '1', 'No project');
      expect(find.text('Assign project'), findsOneWidget);
      await go(t, '/personal/projects');
      expect(find.text('Unassigned tasks'), findsOneWidget);
      expect(find.text('Paint'), findsOneWidget);
      expect(find.text('Shop'), findsOneWidget);
      expect(
        (await tasks.fetchTasks(TaskMode.personal)).first.projectId,
        isNull,
      );
      await go(t, '/campus/tasks');
      expect(find.text('Projects'), findsNothing);
      expect(find.text('House'), findsOneWidget);
      await tap(t, 'Campus only');
      expect(find.text('Assign project'), findsNothing);
    },
  );

  testWidgets(
    'FR-P10 failed reads retry, cancelled and pending moves keep membership until acknowledged',
    (t) async {
      viewport(t, const Size(520, 1200));
      projects.fail = true;
      await mount(t);
      expect(find.textContaining('No projects yet'), findsNothing);
      projects.fail = false;
      await tap(t, 'Retry projects');
      await tap(t, 'Add project');
      await name(t, 'Home');
      await tapVisible(t, find.byKey(const ValueKey('assign-1')));
      await tap(t, 'Cancel');
      expect(tasks.moves, 0);
      tasks.gate = Completer<void>();
      tasks.fail = true;
      await move(t, '1', 'Home');
      await tap(t, 'Saving…');
      expect(tasks.moves, 1);
      tasks.gate!.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('Reconnect and try again'), findsOneWidget);
      expect(
        (await tasks.fetchTasks(TaskMode.personal)).first.projectId,
        isNull,
      );
      tasks.fail = false;
      await tap(t, 'Save changes');
      expect(tasks.moves, 2);
      expect(find.text('0 of 1 complete · 1 overdue'), findsOneWidget);
    },
  );

  testWidgets(
    'FR-P10 the project form works on a narrow screen at large text size',
    (t) async {
      viewport(t, const Size(320, 700), 3);
      await mount(t);
      await t.scrollUntilVisible(
        find.text('Add project'),
        260,
        scrollable: find.byType(Scrollable).last,
      );
      await tap(t, 'Add project');
      await name(t, 'Home');
      expect((await projects.list(TaskMode.personal)).single.title, 'Home');
      expect(t.takeException(), isNull);
    },
  );
}
