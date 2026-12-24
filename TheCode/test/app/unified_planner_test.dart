import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/demo_tasks.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/personal/application/project_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../support/navigation.dart';

void main() {
  late InMemoryProjectRepository projects;
  late InMemoryTaskRepository tasks;
  Future<void> mount(
    WidgetTester tester, {
    String path = '/personal',
    bool welcome = false,
    double width = 390,
    double scale = 1,
    ThemeMode theme = ThemeMode.light,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    projects = InMemoryProjectRepository('demo');
    tasks = InMemoryTaskRepository(demoTasks);
    final navigation = testNavigation(
      auth: TestAuthSession(authenticated: !welcome),
      store: welcome ? MemoryNavigationStore() : null,
    );
    await navigation.initialize();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          projectRepositoryProvider.overrideWithValue(projects),
        ],
        child: TarteebApp(
          initialLocation: path,
          navigation: navigation,
          demoAccessEnabled: true,
          themeMode: theme,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.tap(finder);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets(
    'welcome opens one planner, with both sets of tasks and status filters',
    (t) async {
      await mount(t, welcome: true, path: '/onboarding');
      await tap(t, find.text('Let’s Start'));
      expect(find.text('Campus'), findsNothing);
      expect(find.text('Personal'), findsNothing);
      expect(find.text('Task Groups'), findsOneWidget);
      await tap(t, find.text('View Tasks'));
      await tap(t, find.text('In progress').first);
      expect(find.text('Review lecture notes'), findsOneWidget);
      expect(find.text('Pick up groceries'), findsOneWidget);
      expect(find.text('Plan the study week'), findsNothing);
      await tap(t, find.text('Pick up groceries'));
      expect(find.text('Pick up groceries'), findsOneWidget);
      await tap(t, find.text('Back to tasks'));
      await tap(t, find.byTooltip('Tools'));
      expect(find.text('Planning'), findsOneWidget);
      await tap(t, find.byTooltip('Home'));
      expect(find.text('Task Groups'), findsOneWidget);
    },
  );
  testWidgets('quick add creates and reopens a project with its details', (
    t,
  ) async {
    await mount(t, path: '/campus');
    await tap(t, find.byTooltip('Add'));
    await tap(t, find.text('Add Project'));
    await t.enterText(find.byType(TextFormField).first, 'Launch');
    await t.enterText(
      find.byType(TextFormField).last,
      'Check the final design',
    );
    await tap(t, find.text('Start date'));
    await tap(t, find.text('OK'));
    await tap(t, find.text('End date'));
    await tap(t, find.text('OK'));
    await tap(t, find.text('Change icon'));
    await tap(t, find.text('Study').last);
    await tap(t, find.text('Add Project').last);
    final project = (await projects.list(TaskMode.personal)).single;
    expect(project.title, 'Launch');
    expect(project.group, 'Work');
    expect(project.description, 'Check the final design');
    expect(project.startDate, isNotNull);
    expect(project.endDate, project.startDate);
    expect(project.symbol, 2);
    await tap(t, find.byTooltip('Projects'));
    expect(find.text('Launch'), findsOneWidget);
    await tap(t, find.text('Edit Project'));
    expect(find.text('Check the final design'), findsOneWidget);
  });
  testWidgets('quick add saves a task and shows it in the unified list', (
    t,
  ) async {
    await mount(t);
    await tap(t, find.byTooltip('Add'));
    await tap(t, find.text('Add Task'));
    await t.enterText(find.byType(TextFormField).first, 'Buy bread');
    await tap(t, find.byTooltip('Create task'));
    expect(
      (await tasks.fetchTasks(TaskMode.personal))
          .any((t) => t.title == 'Buy bread'),
      isTrue,
    );
    await tap(t, find.text('All dates'));
    await t.scrollUntilVisible(
      find.text('Buy bread'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Buy bread'), findsOneWidget);
  });
  testWidgets('narrow dark planner supports larger text', (t) async {
    await mount(
      t,
      path: '/campus',
      width: 320,
      scale: 1.6,
      theme: ThemeMode.dark,
    );
    expect(t.takeException(), isNull);
    await tap(t, find.byTooltip('Tasks'));
    await tap(t, find.byTooltip('Add'));
    await tap(t, find.text('Add Project'));
    expect(find.text('Project name'), findsOneWidget);
  });
}
