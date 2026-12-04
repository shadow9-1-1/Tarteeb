import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/personal/application/personal_focus_providers.dart';
import 'package:tarteeb/features/personal/presentation/personal_focus_screen.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_screen.dart';
import 'package:tarteeb/features/shared/settings/application/settings_providers.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/focus.dart';
import '../../support/personal_focus.dart';

void main() {
  late DateTime now;
  late FocusTimerViewModel model;
  late MemoryFocusHistory history;
  late ProviderContainer container;
  setUp(() async {
    now = DateTime.utc(2026, 12, 4, 12);
    history = MemoryFocusHistory();
    final tasks = InMemoryTaskRepository([
      const Task(
        id: 'personal',
        title: 'Read a chapter',
        mode: TaskMode.personal,
      ),
      const Task(
        id: 'done',
        title: 'Finished task',
        mode: TaskMode.personal,
        isCompleted: true,
      ),
      const Task(
        id: 'campus',
        title: 'Private Campus assignment',
        mode: TaskMode.campus,
      ),
    ]);
    model = FocusTimerViewModel(
      MemoryFocusTimers(),
      clock: () => now,
      linkTask: (owner, id) =>
          container.read(personalFocusActionsProvider).link(owner, id),
      saveSession: (timer) =>
          container.read(personalFocusActionsProvider).save(timer),
    );
    container = ProviderContainer(
      overrides: [
        taskRepositoryProvider.overrideWithValue(tasks),
        personalFocusRepositoryProvider.overrideWithValue(history),
        focusSettingsProvider.overrideWith(
          (ref) async => FocusSettings(sessionMinutes: 2),
        ),
        focusTimerViewModelProvider.overrideWithValue(model),
      ],
    );
    addTearDown(model.dispose);
    addTearDown(container.dispose);
  });
  Future<void> mount(
    WidgetTester tester, {
    String task = 'personal',
    bool campus = false,
  }) async {
    if (model.state.owner != 'alice') await model.configure('alice');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                campus
                    ? const FocusScreen(mode: TaskMode.campus)
                    : PersonalFocusScreen(initialTaskId: task),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle();
    if (finder.evaluate().isEmpty) {
      final scroll = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;
      tester.state<ScrollableState>(scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(finder, 250, scrollable: scroll);
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await reveal(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'task selection is inert until Start; finish displays linked history',
    (tester) async {
      await mount(tester);
      expect(model.state.timer, isNull);
      await tap(tester, find.text('Start focus'));
      expect(model.state.timer!.taskLink!.taskId, 'personal');
      now = now.add(const Duration(seconds: 15));
      await tap(tester, find.text('Pause'));
      now = now.add(const Duration(minutes: 5));
      await tap(tester, find.text('Resume'));
      now = now.add(const Duration(seconds: 50));
      await tap(tester, find.text('Finish'));
      expect(find.text('Focus session saved.'), findsOneWidget);
      await reveal(tester, find.text('1m 5s focused'));
      expect(find.text('1m 5s focused'), findsOneWidget);
      expect(history.records.length, 1);
      expect(
        AppRoutes.destination('/personal/focus?task=personal'),
        '/personal/focus?task=personal',
      );
      expect(
        AppRoutes.destination('/personal/focus?task=../../other'),
        '/personal/focus',
      );
    },
  );
  testWidgets(
    'missing/completed task is explicit; Campus hides Personal task title',
    (tester) async {
      await mount(tester, task: 'done');
      expect(find.textContaining('no longer available'), findsOneWidget);
      await mount(tester);
      await tap(tester, find.text('Start focus'));
      await mount(tester, campus: true);
      expect(find.text('Linked task: Read a chapter'), findsNothing);
      expect(find.text('Open Personal focus'), findsOneWidget);
      now = now.add(const Duration(seconds: 3));
      await model.finish();
      await tester.pumpAndSettle();
      expect(find.text('Start focus'), findsOneWidget);
      expect(find.text('Linked task: Read a chapter'), findsNothing);
      await tap(tester, find.text('Start focus'));
      expect(model.state.timer!.mode, TaskMode.campus);
    },
  );
  testWidgets(
    'failed history save is retryable without replacing the session',
    (tester) async {
      await mount(tester);
      await tap(tester, find.text('Start focus'));
      now = now.add(const Duration(seconds: 5));
      history.failWrite = true;
      await tap(tester, find.text('Finish'));
      expect(find.text('Retry saving session'), findsOneWidget);
      expect(find.text('Start focus'), findsNothing);
      history.failWrite = false;
      await tap(tester, find.text('Retry saving session'));
      expect(find.text('Focus session saved.'), findsOneWidget);
      expect(history.records.length, 1);
    },
  );
  testWidgets('narrow 3x layout supports task focus and expanded durations', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(tester);
    await tap(tester, find.text('Configure durations'));
    await tester.ensureVisible(find.text('Save durations'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
