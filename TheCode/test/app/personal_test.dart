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
import 'package:tarteeb/features/personal/presentation/personal_widgets.dart';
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
    'daily progress uses shared tasks and every quick action navigates',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await mount(tester);
      await tester.pumpAndSettle();
      expect(find.text('Your personal day'), findsOneWidget);
      expect(find.text('2 of 6 tasks complete'), findsOneWidget);
      expect(find.text('33%'), findsOneWidget);
      expect(find.text('25 min'), findsOneWidget);
      expect(find.text('2 of 3 habits complete'), findsOneWidget);
      expect(find.text('Review lecture notes'), findsNothing);
      for (final label in ['Personal tasks', 'View all tasks']) {
        await tapVisible(tester, find.text(label));
        expect(
          router(tester).routeInformationProvider.value.uri.path,
          '/personal/tasks',
        );
        expect(find.text('Prepare for Monday'), findsOneWidget);
        expect(find.text('Completed'), findsNWidgets(2));
        expect(find.text('To do'), findsNWidgets(4));
        await tapVisible(tester, find.text('Personal dashboard'));
      }
      await tapVisible(tester, find.text('Pick up groceries'));
      expect(
        router(tester).routeInformationProvider.value.uri.path,
        '/personal/tasks/personal-3',
      );
      await tapVisible(tester, find.text('Back to Personal tasks'));
      await tapVisible(tester, find.text('Personal dashboard'));
      for (final label in ['Open planner', 'See focus plan']) {
        await tapVisible(tester, find.text(label));
        expect(
          router(tester).routeInformationProvider.value.uri.path,
          '/personal/planner',
        );
        expect(find.text('Your daily planner'), findsOneWidget);
        expect(find.text('15:00–15:35'), findsOneWidget);
        await tapVisible(tester, find.text('Personal dashboard'));
      }
      expect(tester.takeException(), isNull);
    },
  );

  for (final path in ['/personal/tasks', '/personal/planner']) {
    testWidgets(
      '$path is guarded, restored after login and retained across modes',
      (tester) async {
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
        await tester.tap(find.text('Campus'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Personal'));
        await tester.pumpAndSettle();
        expect(router(tester).routeInformationProvider.value.uri.path, path);
        expect(AppRoutes.destination(path), path);
      },
    );
  }

  testWidgets('personal data can load, fail safely and retry to empty', (
    tester,
  ) async {
    final pending = Completer<PersonalData>();
    var calls = 0;
    await mount(
      tester,
      source: () {
        calls++;
        return calls == 1 ? pending.future : Future.value(const PersonalData());
      },
      repository: InMemoryTaskRepository([]),
    );
    await tester.pump();
    expect(find.text('Loading your personal day'), findsOneWidget);
    pending.completeError(StateError('Private provider details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Private provider'), findsNothing);
    await tapVisible(tester, find.text('Retry'));
    expect(calls, 2);
    expect(find.text('0 of 0 tasks complete'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('Your daily habits will appear here.'), findsOneWidget);
    await tapVisible(tester, find.text('Open planner'));
    expect(find.text('Room for what matters'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('task errors retry independently of focus and habits', (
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
    expect(find.text('25 min'), findsOneWidget);
    await tapVisible(tester, find.text('Retry tasks'));
    expect(repository.calls, 2);
    expect(find.text('2 of 6 tasks complete'), findsOneWidget);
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
              await tester.scrollUntilVisible(
                find.text('Your personal day'),
                100,
              );
              await tester.pumpAndSettle();
              final progress = tester.getTopLeft(
                find.byType(PersonalProgressCard),
              );
              final focus = tester.getTopLeft(find.byType(PersonalFocusCard));
              if (size.width >= 800 && scale == 1) {
                expect(focus.dy, progress.dy);
                expect(focus.dx, greaterThan(progress.dx));
              } else {
                expect(focus.dy, greaterThan(progress.dy));
              }
            }
            for (final paragraph in tester.renderObjectList<RenderParagraph>(
              find.byType(RichText),
            )) {
              expect(paragraph.didExceedMaxLines, isFalse);
              final painter = TextPainter(
                text: paragraph.text,
                textDirection: paragraph.textDirection,
                textScaler: paragraph.textScaler,
              )..layout(maxWidth: paragraph.size.width);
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
