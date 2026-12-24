import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/demo_tasks.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/widgets/app_button.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../support/navigation.dart';

GoRouter router(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
        as GoRouter;

Future<void> mount(
  WidgetTester tester,
  InMemoryTaskRepository repository, {
  String path = '/personal/tasks',
  bool signedIn = true,
  ThemeMode theme = ThemeMode.light,
}) async {
  final navigation = testNavigation(
    auth: TestAuthSession(authenticated: signedIn),
  );
  await navigation.initialize();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [taskRepositoryProvider.overrideWithValue(repository)],
      child: TarteebApp(
        navigation: navigation,
        initialLocation: path,
        demoAccessEnabled: true,
        themeMode: theme,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void viewport(WidgetTester tester, Size size, [double scale = 1]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Finder action(String label) => find.widgetWithText(AppButton, label);

class FailingWrites extends InMemoryTaskRepository {
  FailingWrites() : super([]);
  bool fail = true;
  Completer<void>? pending;
  int creates = 0;

  @override
  Future<Task> createTask({
    required TaskMode mode,
    required String title,
    String notes = '',
    TaskPriority priority = TaskPriority.normal,
    TaskStatus status = TaskStatus.toDo,
    String? dueDate,
    TaskRepeat? repeat,
    DateTime? startsAt,
    DateTime? endsAt,
    TaskChecklist checklist = const TaskChecklist.empty(),
    TaskAttributes attributes = const TaskAttributes.empty(),
  }) async {
    creates++;
    await pending?.future;
    if (fail) throw StateError('Private backend failure');
    return super.createTask(
      mode: mode,
      title: title,
      notes: notes,
      priority: priority,
      status: status,
      dueDate: dueDate,
      repeat: repeat,
      startsAt: startsAt,
      endsAt: endsAt,
      checklist: checklist,
      attributes: attributes,
    );
  }

  @override
  Future<Task> updateTask(Task task, {TaskChecklist? expectedChecklist}) async {
    if (fail) throw StateError('Private update failure');
    return super.updateTask(task, expectedChecklist: expectedChecklist);
  }

  @override
  Future<Task> setTaskStatus({
    required String id,
    required TaskMode mode,
    required TaskStatus status,
  }) async {
    if (fail) throw StateError('Private update failure');
    return super.setTaskStatus(id: id, mode: mode, status: status);
  }

  int deletes = 0;
  @override
  Future<void> deleteTask(Task task) async {
    deletes++;
    await pending?.future;
    if (fail) throw StateError('Private delete failure');
    await super.deleteTask(task);
  }
}

void main() {
  testWidgets(
    'the top save button validates and saves a short task without scrolling',
    (tester) async {
      viewport(tester, const Size(390, 844));
      final repository = InMemoryTaskRepository([]);
      await mount(tester, repository, path: '/personal/tasks/new');
      final save = find.byTooltip('Create task');
      expect(save.hitTestable(), findsOneWidget);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Enter a task title.'), findsOneWidget);
      expect(await repository.fetchTasks(TaskMode.personal), isEmpty);

      await tester.enterText(
        find.byType(TextFormField).first,
        'Water the plants',
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        (await repository.fetchTasks(TaskMode.personal)).single.title,
        'Water the plants',
      );
      expect(find.text('Task created.'), findsOneWidget);
    },
  );

  for (final mode in TaskMode.values) {
    testWidgets(
      '${mode.name}: blank validation, create, detail, edit and status persist in its list',
      (tester) async {
        viewport(tester, const Size(900, 1400));
        final repository = InMemoryTaskRepository([]);
        await mount(tester, repository, path: '/${mode.name}/tasks');
        await tapVisible(tester, action('New task'));
        await tapVisible(tester, action('Create task'));
        expect(find.text('Enter a task title.'), findsOneWidget);
        await tester.enterText(find.byType(TextFormField).first, '   ');
        await tapVisible(tester, action('Create task'));
        expect(await repository.fetchTasks(mode), isEmpty);

        await tester.enterText(
          find.byType(TextFormField).first,
          '  Pay electricity bill  ',
        );
        await tester.enterText(
          find.byType(TextFormField).last,
          'Use the payment reference',
        );
        await tester.enterText(find.byType(TextFormField).at(1), '2026-02-30');
        await tapVisible(tester, action('Create task'));
        expect(find.text('Enter a valid date as YYYY-MM-DD.'), findsOneWidget);
        expect(await repository.fetchTasks(mode), isEmpty);
        await tester.enterText(find.byType(TextFormField).at(1), '2024-02-29');
        await tapVisible(tester, find.widgetWithText(ChoiceChip, 'High'));
        await tapVisible(
          tester,
          find.widgetWithText(ChoiceChip, 'In progress'),
        );
        await tapVisible(tester, action('Create task'));
        expect(
          router(tester).routeInformationProvider.value.uri.path,
          '/${mode.name}/tasks',
        );
        expect(find.text('Pay electricity bill'), findsOneWidget);
        expect(find.text('Task created.'), findsOneWidget);
        final created = (await repository.fetchTasks(mode)).single;
        expect(created.priority, TaskPriority.high);
        expect(created.status, TaskStatus.inProgress);
        expect(created.dueDate, '2024-02-29');
        expect(find.text('Due 2024-02-29'), findsOneWidget);
        final otherMode = mode == TaskMode.campus
            ? TaskMode.personal
            : TaskMode.campus;
        expect(await repository.fetchTasks(otherMode), isEmpty);

        await tapVisible(tester, find.text('Pay electricity bill'));
        expect(
          router(tester).routeInformationProvider.value.uri.path,
          '/${mode.name}/tasks/${created.id}',
        );
        expect(find.text('Use the payment reference'), findsOneWidget);
        await tapVisible(tester, action('Edit task'));
        expect(
          tester
              .widget<TextFormField>(find.byType(TextFormField).first)
              .controller!
              .text,
          'Pay electricity bill',
        );
        await tester.enterText(
          find.byType(TextFormField).first,
          'Pay water bill',
        );
        await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Low'));
        await tester.enterText(find.byType(TextFormField).at(1), '2027-01-15');
        await tapVisible(tester, action('Save changes'));
        expect(find.text('Task updated.'), findsOneWidget);
        expect(find.text('Pay water bill'), findsOneWidget);
        expect(find.text('Low priority'), findsOneWidget);
        expect(find.text('Due 2027-01-15'), findsOneWidget);
        await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Completed'));
        expect(find.text('Task marked completed.'), findsOneWidget);
        expect((await repository.fetchTasks(mode)).single.isCompleted, isTrue);
        expect(
          (await repository.fetchTasks(mode)).single.dueDate,
          '2027-01-15',
        );
        await tapVisible(
          tester,
          find.text(
            'Back to ${mode == TaskMode.campus ? 'Campus' : 'Personal'} tasks',
          ),
        );
        expect(find.text('Pay water bill'), findsOneWidget);
        expect(find.text('Completed'), findsOneWidget);
        router(tester).go('/${otherMode.name}/tasks');
        await tester.pumpAndSettle();
        expect(find.text('Pay water bill'), findsNothing);
        router(tester).go('/${mode.name}/tasks');
        await tester.pumpAndSettle();
        expect(find.text('Pay water bill'), findsOneWidget);
        if (mode == TaskMode.personal) {
          router(tester).go('/personal');
          await tester.pumpAndSettle();
          expect(find.text('1 of 1 tasks complete'), findsOneWidget);
        }
        router(tester).go('/${mode.name}/tasks/${created.id}/edit');
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).at(1), '');
        await tapVisible(tester, action('Save changes'));
        expect(find.text('No due date'), findsOneWidget);
        await tapVisible(tester, action('Delete task'));
        await tapVisible(tester, action('Cancel'));
        expect(await repository.fetchTasks(mode), hasLength(1));
        await tapVisible(tester, action('Delete task'));
        await tapVisible(tester, action('Delete task').last);
        expect(find.text('Task deleted.'), findsOneWidget);
        expect(await repository.fetchTasks(mode), isEmpty);
        router(tester).go('/${mode.name}/tasks/${created.id}');
        await tester.pumpAndSettle();
        expect(find.text('Task not found'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'delete failure can retry; pending delete disables duplicate writes',
    (tester) async {
      viewport(tester, const Size(900, 1400));
      final repository = FailingWrites()..fail = false;
      final task = await repository.createTask(
        mode: TaskMode.personal,
        title: 'Delete me',
      );
      repository.fail = true;
      await mount(tester, repository, path: '/personal/tasks/${task.id}');
      await tapVisible(tester, action('Delete task'));
      await tapVisible(tester, action('Delete task').last);
      expect(
        find.text('Task could not be deleted. Please try again.'),
        findsOneWidget,
      );
      expect(await repository.fetchTasks(TaskMode.personal), hasLength(1));
      repository.fail = false;
      repository.pending = Completer<void>();
      await tapVisible(tester, action('Delete task'));
      await tester.tap(action('Delete task').last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Deleting task'), findsOneWidget);
      expect(tester.widget<AppButton>(action('Edit task')).onPressed, isNull);
      expect(tester.widget<AppButton>(action('Delete task')).onPressed, isNull);
      expect(repository.deletes, 2);
      repository.pending!.complete();
      await tester.pumpAndSettle();
      expect(await repository.fetchTasks(TaskMode.personal), isEmpty);
      expect(find.text('Task deleted.'), findsOneWidget);
    },
  );

  testWidgets(
    'calendar selection marks date-only edits dirty and discard restores deadline',
    (tester) async {
      viewport(tester, const Size(900, 1400));
      final repository = InMemoryTaskRepository([
        const Task(
          id: 'dated',
          title: 'Dated task',
          mode: TaskMode.personal,
          dueDate: '2026-12-01',
        ),
      ]);
      await mount(tester, repository, path: '/personal/tasks/dated/edit');
      await tapVisible(tester, find.text('Choose due date'));
      await tapVisible(tester, find.text('15').last);
      await tapVisible(tester, find.text('OK'));
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller!
            .text,
        '2026-12-15',
      );
      await tapVisible(tester, action('Cancel'));
      expect(find.text('Discard changes?'), findsOneWidget);
      await tapVisible(tester, action('Keep editing'));
      await tapVisible(tester, action('Cancel'));
      await tapVisible(tester, action('Discard changes'));
      expect(find.text('Due 2026-12-01'), findsOneWidget);
      expect(
        (await repository.fetchTasks(TaskMode.personal)).single.dueDate,
        '2026-12-01',
      );
    },
  );

  testWidgets('cancel and system back confirm dirty changes without saving', (
    tester,
  ) async {
    viewport(tester, const Size(900, 1400));
    final repository = InMemoryTaskRepository(demoTasks);
    await mount(tester, repository, path: '/personal/tasks/personal-3/edit');
    await tester.enterText(find.byType(TextFormField).first, 'Unsaved title');
    await tapVisible(tester, action('Cancel'));
    expect(find.text('Discard changes?'), findsOneWidget);
    await tapVisible(tester, action('Keep editing'));
    expect(find.text('Unsaved title'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tapVisible(tester, action('Discard changes'));
    expect(find.text('Pick up groceries'), findsOneWidget);
    expect(
      (await repository.fetchTasks(TaskMode.personal))
          .firstWhere((task) => task.id == 'personal-3')
          .title,
      'Pick up groceries',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'save failure keeps input; retry saves once and pending save disables actions',
    (tester) async {
      viewport(tester, const Size(900, 1400));
      final repository = FailingWrites();
      await mount(tester, repository, path: '/personal/tasks/new');
      await tester.enterText(
        find.byType(TextFormField).first,
        'Keep this draft',
      );
      await tapVisible(tester, action('Create task'));
      expect(find.textContaining('Task could not be saved.'), findsOneWidget);
      expect(find.textContaining('Private backend'), findsNothing);
      expect(find.text('Keep this draft'), findsOneWidget);
      repository.fail = false;
      repository.pending = Completer<void>();
      await tester.ensureVisible(action('Create task'));
      await tester.pumpAndSettle();
      await tester.tap(action('Create task'));
      await tester.pump();
      expect(find.text('Saving task'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField).first).enabled,
        isFalse,
      );
      final save = tester.widget<FilledButton>(
        find.descendant(
          of: find.byType(AppButton).first,
          matching: find.byType(FilledButton),
        ),
      );
      expect(save.onPressed, isNull);
      repository.pending!.complete();
      await tester.pumpAndSettle();
      expect(await repository.fetchTasks(TaskMode.personal), hasLength(1));
      expect(repository.creates, 2);

      await tapVisible(tester, find.text('Keep this draft'));
      repository.fail = true;
      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Completed'));
      expect(
        find.text('Status could not be updated. Please try again.'),
        findsOneWidget,
      );
      expect(
        (await repository.fetchTasks(TaskMode.personal)).single.isCompleted,
        isFalse,
      );
      repository.fail = false;
      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Completed'));
      expect(
        (await repository.fetchTasks(TaskMode.personal)).single.isCompleted,
        isTrue,
      );
    },
  );

  for (final suffix in ['', '/edit']) {
    testWidgets('wrong-mode and missing task $suffix show safe navigation', (
      tester,
    ) async {
      await mount(
        tester,
        InMemoryTaskRepository(demoTasks),
        path: '/campus/tasks/personal-3$suffix',
      );
      expect(find.text('Task not found'), findsOneWidget);
      expect(find.text('Pick up groceries'), findsNothing);
      await tapVisible(
        tester,
        find.text(suffix.isEmpty ? 'Back to Campus tasks' : 'Back to tasks'),
      );
      expect(
        router(tester).routeInformationProvider.value.uri.path,
        '/campus/tasks',
      );
    });
  }

  testWidgets('editor deep link stays guarded and restores after sign-in', (
    tester,
  ) async {
    await mount(
      tester,
      InMemoryTaskRepository(demoTasks),
      path: '/personal/tasks/personal-3/edit',
      signedIn: false,
    );
    expect(find.byType(TextFormField), findsNothing);
    await tapVisible(tester, find.text('Enter demo workspace'));
    expect(
      router(tester).routeInformationProvider.value.uri.path,
      '/personal/tasks/personal-3/edit',
    );
    expect(find.text('Pick up groceries'), findsOneWidget);
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    for (final (size, scale) in [
      (const Size(320, 568), 3.0),
      (const Size(1280, 900), 1.0),
    ]) {
      testWidgets(
        '${theme.name} task list, detail and form fit $size at $scale',
        (tester) async {
          viewport(tester, size, scale);
          await mount(tester, InMemoryTaskRepository(demoTasks), theme: theme);
          for (final path in [
            '/personal/tasks',
            '/personal/tasks/personal-3',
            '/personal/tasks/new',
            '/personal/tasks/personal-3/edit',
          ]) {
            router(tester).go(path);
            await tester.pumpAndSettle();
            await tester.drag(
              find.byType(CustomScrollView).last,
              const Offset(0, -400),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            for (final paragraph in tester.renderObjectList<RenderParagraph>(
              find.byType(RichText),
            )) {
              expect(
                paragraph.didExceedMaxLines,
                isFalse,
                reason: paragraph.text.toPlainText(),
              );
            }
            if (path.endsWith('/new') || path.endsWith('/edit')) {
              await tester.enterText(
                find.byType(TextFormField).first,
                'A longer task title that wraps on a small screen',
              );
              tester.view.viewInsets = const FakeViewPadding(bottom: 240);
              await tester.pumpAndSettle();
              final button = action(
                path.endsWith('/new') ? 'Create task' : 'Save changes',
              );
              await tester.ensureVisible(button);
              await tester.pumpAndSettle();
              expect(button.hitTestable(), findsOneWidget);
              expect(tester.takeException(), isNull);
              tester.view.resetViewInsets();
            }
          }
        },
      );
    }
  }
}
