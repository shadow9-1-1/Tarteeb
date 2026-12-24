import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/demo_tasks.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/personal/application/personal_providers.dart';
import 'package:tarteeb/features/personal/domain/personal_data.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_repository.dart';

import '../support/task_repository.dart';

import '../support/navigation.dart';

GoRouter router(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
        as GoRouter;

Future<void> mount(
  WidgetTester tester, {
  String path = '/personal',
  Future<PersonalData> Function()? source,
  TaskRepository? repository,
  bool signedIn = true,
  ThemeMode theme = ThemeMode.light,
}) async {
  final navigation = testNavigation(
    auth: TestAuthSession(authenticated: signedIn),
  );
  await navigation.initialize();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (source != null) personalSourceProvider.overrideWithValue(source),
        taskRepositoryProvider.overrideWithValue(
          repository ?? InMemoryTaskRepository(demoTasks),
        ),
      ],
      child: TarteebApp(
        navigation: navigation,
        initialLocation: path,
        themeMode: theme,
        demoAccessEnabled: true,
      ),
    ),
  );
}

class RetryTasks extends ReadOnlyTaskRepository {
  int calls = 0;
  @override
  Future<List<Task>> fetchTasks(TaskMode mode) async {
    calls++;
    if (calls == 1) throw StateError('Private task backend details');
    return demoTasks.where((task) => task.mode == mode).toList();
  }
}

void main() {
  testWidgets(
    'daily progress combines both sources and links to details and planner',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await mount(tester);
      await tester.pumpAndSettle();
      expect(find.text('Task Groups'), findsOneWidget);
      expect(find.text('25%'), findsWidgets);
      await openTaskList(tester);
      expect(find.text('Review lecture notes'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Pick up groceries'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tapVisible(tester, find.text('Pick up groceries'));
      expect(
        router(tester).routeInformationProvider.value.uri.path,
        '/personal/tasks/personal-3',
      );
      await tapVisible(tester, find.text('Back to tasks'));
      await openTool(tester, 'Planner');
      expect(
        router(tester).routeInformationProvider.value.uri.path,
        '/personal/planner',
      );
      expect(find.text('Planner'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final path in ['/personal/tasks', '/personal/planner']) {
    testWidgets('$path is guarded and can be reopened from the planner', (
      tester,
    ) async {
      var requests = 0;
      await mount(
        tester,
        path: path,
        signedIn: false,
        source: () async {
          requests++;
          return samplePersonal;
        },
      );
      await tester.pumpAndSettle();
      expect(requests, 0);
      expect(find.text('Sign in to Tarteeb'), findsOneWidget);
      await tapVisible(tester, find.text('Enter demo workspace'));
      expect(router(tester).routeInformationProvider.value.uri.path, path);
      await tapVisible(tester, find.byTooltip('Home').first);
      expect(find.text('View Tasks'), findsOneWidget);
      if (path.endsWith('tasks')) {
        await tapVisible(tester, find.byTooltip('Tasks'));
      } else {
        await openTool(tester, 'Planner');
      }
      expect(router(tester).routeInformationProvider.value.uri.path, path);
      expect(AppRoutes.destination(path), path);
    });
  }

  testWidgets('personal data can load, fail safely and retry to empty', (
    tester,
  ) async {
    final pending = Completer<PersonalData>();
    var calls = 0;
    await mount(
      tester,
      path: '/personal/upcoming',
      source: () {
        calls++;
        return calls == 1 ? pending.future : Future.value(const PersonalData());
      },
      repository: InMemoryTaskRepository([]),
    );
    await tester.pump();
    expect(find.text('Loading your plan'), findsOneWidget);
    pending.completeError(StateError('Private provider details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Private provider'), findsNothing);
    await tapVisible(tester, find.text('Retry'));
    expect(calls, 2);
    expect(find.text('Room for what matters'), findsOneWidget);
    await tapVisible(tester, find.byTooltip('Home'));
    expect(find.text('Your day is clear'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('task errors retry both sources and recover the planner', (
    tester,
  ) async {
    final repository = RetryTasks();
    await mount(tester, repository: repository);
    await tester.pumpAndSettle();
    expect(
      find.text('Tasks could not be loaded. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('Private task'), findsNothing);
    await tapVisible(tester, find.text('Retry'));
    expect(repository.calls, 4);
    expect(find.text('25%'), findsWidgets);
  });

  test('progress handles empty and fully completed Personal tasks', () async {
    for (final items in [
      <Task>[],
      [
        const Task(
          id: 'done',
          title: 'Done',
          mode: TaskMode.personal,
          isCompleted: true,
        ),
      ],
    ]) {
      final container = ProviderContainer(
        overrides: [
          taskRepositoryProvider.overrideWithValue(
            InMemoryTaskRepository([
              ...items,
              const Task(
                id: 'campus',
                title: 'Unfinished campus work',
                mode: TaskMode.campus,
              ),
            ]),
          ),
        ],
      );
      final subscription = container.listen(
        personalTaskProgressProvider,
        (_, _) {},
      );
      await container.read(tasksProvider(TaskMode.personal).future);
      expect(
        container.read(personalTaskProgressProvider).requireValue,
        items.isEmpty ? 0 : 1,
      );
      subscription.close();
      container.dispose();
    }
    expect(const PersonalData(focusMinutes: 80).focusProgress, 1);
    expect(const PersonalData(focusGoalMinutes: 0).focusProgress, 0);
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 3.0),
      (const Size(568, 320), 3.0),
      (const Size(1280, 900), 1.0),
    ]) {
      testWidgets(
        '${theme.name} Personal pages fit $size at $scale text scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await mount(tester, theme: theme);
          for (final path in [
            '/personal',
            '/personal/tasks',
            '/personal/planner',
          ]) {
            router(tester).go(path);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            if (path == '/personal') {
              expect(find.text('View Tasks'), findsOneWidget);
              expect(find.byTooltip('Tools'), findsOneWidget);
            }
            for (final paragraph in tester.renderObjectList<RenderParagraph>(
              find.byType(RichText),
            )) {
              expect(
                paragraph.didExceedMaxLines,
                isFalse,
                reason: '$path ${paragraph.text.toPlainText()}',
              );
              final painter = TextPainter(
                text: paragraph.text,
                textDirection: paragraph.textDirection,
                textScaler: paragraph.textScaler,
              )..layout(maxWidth: paragraph.constraints.maxWidth);
              expect(
                paragraph.size.height + 0.01,
                greaterThanOrEqualTo(painter.height),
                reason: paragraph.text.toPlainText(),
              );
              painter.dispose();
            }
            await tester.drag(
              find.byType(CustomScrollView).last,
              const Offset(0, -6000),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }
}
