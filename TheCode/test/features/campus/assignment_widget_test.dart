import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/presentation/assignment_editor_screen.dart';
import 'package:tarteeb/features/campus/presentation/course_detail_screen.dart';
import 'package:tarteeb/features/campus/presentation/campus_tasks_screen.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/planning_store.dart';
import '../../support/task_repository.dart';

class AssignmentStore extends ControlledPlanningStore {
  AssignmentStore([super.ownerId]);
  int allocations = 0;
  final attempts = <TaskDocument>[];
  @override
  DocumentMetadata newMetadata({bool profile = false}) => DocumentMetadata(
    id: profile ? ownerId : 'assignment-${++allocations}',
    ownerId: ownerId,
  );
  @override
  Future<void> create<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document,
  ) {
    if (document is TaskDocument) attempts.add(document);
    return super.create(codec, document);
  }
}

class StoreTasks extends ReadOnlyTaskRepository {
  StoreTasks(this.store);
  final AssignmentStore store;
  @override
  Future<List<Task>> fetchTasks(TaskMode mode) async => store.records
      .whereType<TaskDocument>()
      .where((t) => t.mode == mode && !t.archived)
      .map((t) => t.toDomain())
      .toList();
}

void main() {
  Future<ProviderContainer> mount(
    WidgetTester tester,
    AssignmentStore store, {
    bool pending = false,
    String? courseId = 'course-1',
    ThemeMode theme = ThemeMode.light,
  }) async {
    Widget page(Widget sliver) =>
        Scaffold(body: CustomScrollView(slivers: [sliver]));
    final router = GoRouter(
      initialLocation: '/editor',
      routes: [
        GoRoute(
          path: '/editor',
          builder: (_, _) => page(AssignmentEditorScreen(courseId: courseId)),
        ),
        GoRoute(
          path: '/campus/courses/:id',
          builder: (_, state) =>
              page(CourseDetailScreen(courseId: state.pathParameters['id']!)),
        ),
        GoRoute(
          path: '/campus/tasks',
          builder: (_, _) => page(const CampusTasksScreen()),
        ),
        GoRoute(
          path: '/campus/courses',
          builder: (_, _) => const Scaffold(body: Text('Course list')),
        ),
      ],
    );
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        appNowProvider.overrideWith(
          (ref) => Stream.value(DateTime.utc(2026, 12, 4)),
        ),
        persistentTasksEnabledProvider.overrideWithValue(true),
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(store),
        ),
        taskRepositoryProvider.overrideWithValue(StoreTasks(store)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          themeMode: theme,
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
        ),
      ),
    );
    if (pending) {
      await tester.pump();
    } else {
      await tester.pumpAndSettle();
    }
    return container;
  }

  Finder save() => find.widgetWithText(FilledButton, 'Create assignment');
  Future<void> tap(WidgetTester tester, Finder finder) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> fill(
    WidgetTester tester, {
    String date = '2027-01-01',
    bool pending = false,
  }) async {
    final title = find.byKey(const ValueKey('assignment-title'));
    await tester.ensureVisible(title);
    await tester.pump();
    await tester.enterText(title, 'Assignment report');
    final due = find.descendant(
      of: find.byKey(const ValueKey('assignment-due')),
      matching: find.byType(TextFormField),
    );
    await tester.ensureVisible(due);
    await tester.pump();
    await tester.enterText(due, date);
  }

  testWidgets(
    'assignment subtasks validate before creating and survive a failed save',
    (tester) async {
      final store = AssignmentStore();
      await mount(tester, store);
      await fill(tester);
      await tap(tester, find.text('Add subtask'));
      await tap(tester, save());
      expect(find.text('Enter a subtask title.'), findsOneWidget);
      expect(store.writes, 0);
      await tester.enterText(find.byType(TextFormField).last, ' Outline ');
      await tap(tester, find.text('Add subtask'));
      await tester.enterText(find.byType(TextFormField).last, 'Review');
      store.writeError = const RepositoryFailure(FailureKind.network);
      await tap(tester, save());
      expect(find.text('Review'), findsOneWidget);
      store.writeError = null;
      await tap(tester, save());
      final first = store.attempts.first;
      final saved = store.attempts.last;
      expect(first.metadata.id, saved.metadata.id);
      expect(saved.checklist.sameItems(first.checklist.items), isTrue);
      expect(saved.checklist.items.map((item) => item.title), [
        'Outline',
        'Review',
      ]);
      expect(find.text('0 of 2 subtasks complete'), findsOneWidget);
    },
  );

  testWidgets(
    'required fields prevent writes and chosen values appear in course and task list',
    (tester) async {
      final store = AssignmentStore();
      await mount(tester, store, courseId: null);
      await tap(tester, save());
      expect(store.writes, 0);
      expect(find.text('Enter a task title.'), findsOneWidget);
      expect(find.text('Enter a due date.'), findsOneWidget);
      expect(find.text('Choose an active course.'), findsOneWidget);
      await tap(tester, find.byType(DropdownButtonFormField<String>));
      await tap(
        tester,
        find.text('SWAPD402 · App Development (2026 Fall)').last,
      );
      await fill(tester, date: '2027-02-30');
      await tap(tester, save());
      expect(store.writes, 0);
      await fill(tester);
      await tap(tester, find.byKey(const ValueKey('assignment-status')));
      await tap(tester, find.text('In progress').last);
      await tap(tester, find.byKey(const ValueKey('assignment-priority')));
      await tap(tester, find.text('High').last);
      await tap(tester, save());
      final task = store.attempts.single;
      expect(task.courseId, 'course-1');
      expect(task.dueDate, '2027-01-01');
      expect(task.status, TaskStatus.inProgress);
      expect(task.priority, TaskPriority.high);
      expect(
        find.byKey(ValueKey('course-assignment-${task.metadata.id}')),
        findsOneWidget,
      );
      await tap(tester, find.text('Campus tasks'));
      expect(find.text('Assignment report'), findsOneWidget);
      expect(find.text('New assignment'), findsOneWidget);
    },
  );
  testWidgets(
    'failure keeps draft and retry uses one ID; pending submission is disabled',
    (tester) async {
      final store = AssignmentStore()
        ..writeError = const RepositoryFailure(FailureKind.network);
      await mount(tester, store);
      await fill(tester);
      await tap(tester, save());
      expect(find.text('Assignment report'), findsOneWidget);
      expect(find.textContaining('Your changes are not saved'), findsOneWidget);
      store.writeError = null;
      store.writeGate = Completer<void>();
      await tap(tester, save());
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Saving…'))
            .onPressed,
        isNull,
      );
      expect(store.allocations, 1);
      expect(store.attempts.map((t) => t.metadata.id).toSet(), {
        'assignment-1',
      });
      store.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AssignmentEditorScreen), findsNothing);
    },
  );
  testWidgets(
    'uncertain create checks the same ID without duplicating a saved record',
    (tester) async {
      final store = AssignmentStore()
        ..writeError = const RepositoryFailure(
          FailureKind.network,
          writeMayHaveCommitted: true,
        );
      await mount(tester, store);
      await fill(tester);
      await tap(tester, save());
      expect(tester.widget<FilledButton>(save()).onPressed, isNull);
      store.records.add(store.attempts.single);
      await tap(tester, find.text('Check saved assignment'));
      expect(store.writes, 1);
      expect(store.allocations, 1);
      expect(
        find.byKey(const ValueKey('course-assignment-assignment-1')),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'loading/error/retry keeps draft and never silently replaces an unavailable course',
    (tester) async {
      final store = AssignmentStore()..readGate = Completer<void>();
      await mount(tester, store, pending: true, courseId: 'foreign-course');
      expect(find.text('Loading your courses'), findsOneWidget);
      await fill(tester);
      store.readError = const RepositoryFailure(FailureKind.network);
      store.readGate!.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(save()).onPressed, isNull);
      store.readError = null;
      await tap(tester, find.text('Retry'));
      expect(find.text('Assignment report'), findsOneWidget);
      expect(
        find.textContaining('selected course is no longer available'),
        findsOneWidget,
      );
      await tap(tester, save());
      expect(find.text('Choose an active course.'), findsOneWidget);
      expect(store.writes, 0);
    },
  );
  testWidgets(
    'no active courses blocks creation; cancel can keep or discard draft',
    (tester) async {
      final store = AssignmentStore()
        ..records.removeWhere((r) => r is CourseDocument);
      await mount(tester, store, courseId: null);
      expect(find.text('No active courses'), findsOneWidget);
      expect(tester.widget<FilledButton>(save()).onPressed, isNull);
      await fill(tester);
      await tap(tester, find.text('Cancel'));
      await tap(tester, find.text('Keep editing'));
      expect(find.text('Assignment report'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      await tap(tester, find.text('Discard changes'));
      expect(find.text('New assignment'), findsOneWidget);
      expect(store.writes, 0);
    },
  );
  testWidgets(
    'account replacement removes old draft and ignores its pending acknowledgement',
    (tester) async {
      final alice = AssignmentStore()..writeGate = Completer<void>();
      final container = await mount(tester, alice);
      await fill(tester);
      await tap(tester, find.text('Add subtask'));
      await tester.enterText(
        find.byType(TextFormField).last,
        'Private outline',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(save());
      await tester.pumpAndSettle();
      await tester.tap(save());
      await tester.pump();
      expect(alice.writes, 1);
      final bob = AssignmentStore('bob');
      container.updateOverrides([
        appNowProvider.overrideWith(
          (ref) => Stream.value(DateTime.utc(2026, 12, 4)),
        ),
        persistentTasksEnabledProvider.overrideWithValue(true),
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(bob),
        ),
        taskRepositoryProvider.overrideWithValue(StoreTasks(bob)),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Assignment report'), findsNothing);
      expect(find.text('Private outline'), findsNothing);
      alice.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AssignmentEditorScreen), findsOneWidget);
      expect(bob.writes, 0);
      expect(find.text('Assignment created.'), findsNothing);
    },
  );
  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('320px assignment form supports 3x text in $theme', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(tester, AssignmentStore(), theme: theme);
      await fill(tester);
      await tap(tester, save());
      expect(tester.takeException(), isNull);
      expect(find.byType(AssignmentEditorScreen), findsNothing);
    });
  }
}
