import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/demo_tasks.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_repository.dart';

import '../support/task_repository.dart';

import '../support/navigation.dart';

class CallbackTaskRepository extends ReadOnlyTaskRepository {
  CallbackTaskRepository(this.fetch);
  final Future<List<Task>> Function(TaskMode) fetch;

  @override
  Future<List<Task>> fetchTasks(TaskMode mode) => fetch(mode);
}

Future<Widget> appWith(TaskRepository repository) async => ProviderScope(
  overrides: [taskRepositoryProvider.overrideWithValue(repository)],
  child: TarteebApp(
    navigation: await readyNavigation(),
    initialLocation: '/campus/tasks',
  ),
);

void main() {
  setUp(mockNavigationPreferences);
  testWidgets('explicit development app shows both task sources offline', (
    tester,
  ) async {
    await tester.pumpWidget(
      createApp(const AppConfig(AppEnvironment.development)),
    );
    await enterDemo(tester);
    expect(find.text('View Tasks'), findsOneWidget);
    await openTaskList(tester);
    for (final title in ['Review lecture notes', 'Pick up groceries']) {
      await tester.scrollUntilVisible(
        find.text(title),
        120,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text(title), findsOneWidget);
    }
    await tapVisible(tester, find.byTooltip('Home').first);
    expect(find.text('View Tasks'), findsOneWidget);
  });

  testWidgets('loading transitions to error and explicit retry recovers', (
    tester,
  ) async {
    final firstRequest = Completer<List<Task>>();
    final retryRequest = Completer<List<Task>>();
    var calls = 0;
    final repository = CallbackTaskRepository((mode) {
      if (mode == TaskMode.personal) return Future.value([]);
      calls++;
      return calls == 1 ? firstRequest.future : retryRequest.future;
    });
    await tester.pumpWidget(await appWith(repository));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    firstRequest.completeError(StateError('Private backend details'));
    await tester.pumpAndSettle();
    expect(
      find.text('Tasks could not be loaded. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('Private backend'), findsNothing);
    expect(calls, 1);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    retryRequest.complete([
      const Task(id: 'c', title: 'Recovered task', mode: TaskMode.campus),
    ]);
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Recovered task'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a late response is merged with the other task source', (
    tester,
  ) async {
    final campus = Completer<List<Task>>();
    final repository = CallbackTaskRepository((mode) async {
      if (mode == TaskMode.campus) return campus.future;
      return [
        const Task(id: 'p', title: 'Personal plan', mode: TaskMode.personal),
      ];
    });
    await tester.pumpWidget(await appWith(repository));
    await tester.pump();
    expect(find.text('Loading tasks'), findsOneWidget);
    campus.complete([
      const Task(id: 'c', title: 'Campus plan', mode: TaskMode.campus),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Personal plan'), findsOneWidget);
    expect(find.text('Campus plan'), findsOneWidget);
  });

  testWidgets('small viewport with large text can render and open tools', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(await appWith(InMemoryTaskRepository(demoTasks)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Tools'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Planning'), findsOneWidget);
  });
}
