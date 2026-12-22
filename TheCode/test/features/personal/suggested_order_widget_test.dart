import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' show action, router, viewport;
import '../../app/task_validation_test.dart' show field;
import '../../support/navigation.dart';

class _Tasks extends InMemoryTaskRepository {
  _Tasks(super.tasks);
  bool fail = false;
  Completer<void>? gate;
  int reads = 0;
  @override
  Future<List<Task>> fetchTasks(TaskMode mode) async {
    reads++;
    await gate?.future;
    if (fail) throw const RepositoryFailure(FailureKind.network);
    return super.fetchTasks(mode);
  }
}

void main() {
  late _Tasks repo;
  late DateTime now;
  setUp(() {
    now = DateTime.utc(2028, 2, 29, 23, 59);
    repo = _Tasks([
      Task(
        id: 'paint',
        mode: TaskMode.personal,
        title: 'Paint',
        dueDate: '2028-02-29',
        attributes: TaskAttributes(estimatedMinutes: 15),
      ),
      const Task(
        id: 'done',
        mode: TaskMode.personal,
        title: 'Already finished',
        isCompleted: true,
      ),
      const Task(id: 'exam', mode: TaskMode.campus, title: 'Campus exam'),
    ]);
  });
  Future<void> mount(
    WidgetTester t, [
    String path = '/personal/suggested-order',
  ]) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
    final nav = testNavigation(auth: TestAuthSession(authenticated: true));
    await nav.initialize();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          appClockProvider.overrideWithValue(() => now),
          taskRepositoryProvider.overrideWithValue(repo),
        ],
        child: TarteebApp(
          navigation: nav,
          initialLocation: path,
          demoAccessEnabled: true,
        ),
      ),
    );
    if (repo.gate == null) {
      await t.pumpAndSettle();
    } else {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  testWidgets(
    'FR-P17 entered priority, date and effort drive suggestions, dashboard and navigation',
    (t) async {
      viewport(t, const Size(900, 1800));
      await mount(t, '/personal/tasks/new');
      await t.enterText(field('Task title'), 'Call home');
      await t.enterText(field('Due date (optional)'), '2028-02-29');
      await t.enterText(field('Estimated effort (minutes, optional)'), '45');
      await tapVisible(t, find.text('High'));
      await tapVisible(t, action('Create task'));
      await tapVisible(t, find.text('Suggested order'));
      expect(find.text('1. Call home'), findsOneWidget);
      expect(find.text('2. Paint'), findsOneWidget);
      expect(find.text('High priority · 45 min'), findsOneWidget);
      expect(find.textContaining('Already finished'), findsNothing);
      expect(find.textContaining('Campus exam'), findsNothing);
      await tapVisible(t, find.text('How tasks are ranked'));
      expect(find.textContaining('Overdue tasks come first'), findsOneWidget);
      await tapVisible(t, find.text('1. Call home'));
      expect(find.text('Call home'), findsOneWidget);
      router(t).pop();
      await t.pumpAndSettle();
      expect(find.text('1. Call home'), findsOneWidget);
      router(t).go('/personal');
      await t.pumpAndSettle();
      expect(find.text('First up · Call home'), findsOneWidget);
      await tapVisible(t, find.text('Suggested order'));
      expect(find.text('1. Call home'), findsOneWidget);
      router(t).go('/campus/tasks');
      await t.pumpAndSettle();
      expect(find.text('Suggested order'), findsNothing);
      await unmount(t);
    },
  );

  testWidgets(
    'FR-I03 Campus order opens the correct task and refreshes between ticks',
    (t) async {
      viewport(t, const Size(900, 1600));
      repo = _Tasks([
        Task(
          id: 'lab',
          mode: TaskMode.campus,
          title: 'Lab',
          courseId: 'course',
          status: TaskStatus.inProgress,
          dueAt: now.add(const Duration(seconds: 15)),
          attributes: TaskAttributes(estimatedMinutes: 25),
        ),
        const Task(
          id: 'quiz',
          mode: TaskMode.campus,
          title: 'Quiz',
          dueDate: '2028-02-29',
          priority: TaskPriority.high,
        ),
        const Task(
          id: 'done',
          mode: TaskMode.campus,
          title: 'Closed',
          isCompleted: true,
        ),
        const Task(id: 'private', mode: TaskMode.personal, title: 'Private'),
      ]);
      await mount(t, '/campus/tasks');
      await tapVisible(t, find.text('Task order'));
      expect(find.text('1. Quiz'), findsOneWidget);
      expect(find.text('2. Lab'), findsOneWidget);
      expect(find.textContaining('Private'), findsNothing);
      expect(find.textContaining('Closed'), findsNothing);
      now = now.add(const Duration(seconds: 16));
      await tapVisible(t, find.text('Refresh order'));
      expect(find.text('1. Lab'), findsOneWidget);
      expect(find.text('Normal priority · 25 min'), findsOneWidget);
      await tapVisible(t, find.text('1. Lab'));
      expect(find.text('Lab'), findsOneWidget);
      router(t).pop();
      await t.pumpAndSettle();
      await tapVisible(t, find.text('All tasks'));
      expect(find.text('Campus tasks'), findsOneWidget);
      expect((await repo.fetchTasks(TaskMode.campus)).map((t) => t.id), [
        'lab',
        'quiz',
        'done',
      ]);
      await unmount(t);
    },
  );

  testWidgets('Campus retry and empty state keep new tasks in Campus', (
    t,
  ) async {
    viewport(t, const Size(900, 1600));
    repo = _Tasks([])..fail = true;
    await mount(t, '/campus/task-order');
    expect(find.text('No open tasks'), findsNothing);
    repo.fail = false;
    await tapVisible(t, find.text('Retry'));
    expect(find.text('No open tasks'), findsOneWidget);
    await tapVisible(t, find.text('New task'));
    expect(
      router(t).routeInformationProvider.value.uri.path,
      '/campus/tasks/new',
    );
    await unmount(t);
  });

  testWidgets('read failure, retry, refresh and all-complete state', (t) async {
    viewport(t, const Size(750, 1150));
    repo
      ..gate = Completer<void>()
      ..fail = true;
    await mount(t);
    expect(find.text('Ordering your tasks'), findsOneWidget);
    repo.gate!.complete();
    await t.pumpAndSettle();
    expect(find.text('No open tasks'), findsNothing);
    repo.fail = false;
    await tapVisible(t, find.text('Retry'));
    expect(find.text('1. Paint'), findsOneWidget);
    await repo.setTaskStatus(
      id: 'paint',
      mode: TaskMode.personal,
      status: TaskStatus.completed,
    );
    await tapVisible(t, find.text('Refresh order'));
    expect(find.text('No open tasks'), findsOneWidget);
    await tapVisible(t, find.text('New task'));
    expect(field('Task title'), findsOneWidget);
    await unmount(t);
  });

  testWidgets('clock changes update visible urgency without another read', (
    t,
  ) async {
    viewport(t, const Size(750, 1150));
    await mount(t);
    expect(find.text('Due today'), findsOneWidget);
    final reads = repo.reads;
    now = now.add(const Duration(minutes: 1));
    await t.pump(const Duration(minutes: 1));
    await t.pumpAndSettle();
    expect(find.text('Overdue · 2028-02-29'), findsOneWidget);
    expect(repo.reads, reads);
    await unmount(t);
  });

  testWidgets('long titles and missing inputs fit narrow large-text layouts', (
    t,
  ) async {
    viewport(t, const Size(320, 800), 2);
    repo = _Tasks([
      Task(id: 'long', mode: TaskMode.personal, title: 'Read ' * 30),
    ]);
    await mount(t);
    await t.scrollUntilVisible(
      find.text('Normal priority · No estimate'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(find.text('No due date'), findsOneWidget);
    expect(t.takeException(), isNull);
    await unmount(t);
  });
}
