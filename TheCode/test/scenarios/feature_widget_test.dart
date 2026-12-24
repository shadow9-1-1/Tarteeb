import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/domain/assignment_draft.dart';
import 'package:tarteeb/features/personal/application/habit_completion_providers.dart';
import 'package:tarteeb/features/personal/application/habit_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_repository.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/dashboard/data/planning_dashboard_repository.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../app/task_flow_test.dart' show action, router, viewport;
import '../app/task_validation_test.dart' as task_form show field;
import '../features/campus/assignment_widget_test.dart'
    show AssignmentStore, StoreTasks;
import '../features/personal/habit_completion_widget_test.dart'
    show ControlledProgress;
import '../support/navigation.dart';
import '../support/planning_store.dart';

final _friday = DateTime.utc(2026, 12, 4, 6);
const _personal = TaskMode.personal;

Future<void> _open(
  WidgetTester t,
  String path,
  List<Override> overrides,
) async {
  // A new navigation controller and provider scope force reads from storage.
  await t.pumpWidget(const SizedBox.shrink());
  await t.pumpAndSettle();
  final navigation = testNavigation(auth: TestAuthSession(authenticated: true));
  await navigation.initialize();
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        appClockProvider.overrideWithValue(() => _friday),
        if (path.startsWith('/personal/')) ...[
          persistentTasksEnabledProvider.overrideWithValue(true),
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(
              ControlledPlanningStore()..records.clear(),
            ),
          ),
        ],
        ...overrides,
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

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _enter(WidgetTester t, Finder input, String text) async {
  await t.ensureVisible(input);
  await t.enterText(input, text);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'UC-03 create a course, link an assignment and correct an invalid exam',
    (t) async {
      viewport(t, const Size(900, 1800));
      final store = AssignmentStore();
      store.records.retainWhere((r) => r is UserDocument);
      final repos = firestorePlanningRepositories(store);
      await _open(t, '/campus/courses', [
        liveDashboardEnabledProvider.overrideWithValue(true),
        dashboardRepositoryProvider.overrideWithValue(
          PlanningDashboardRepository(repos),
        ),
        planningRepositoriesProvider.overrideWithValue(repos),
        persistentTasksEnabledProvider.overrideWithValue(true),
        taskRepositoryProvider.overrideWithValue(StoreTasks(store)),
      ]);
      Future<void> tap(String label) => tapVisible(t, find.text(label));
      Future<void> input(String key, String value) =>
          _enter(t, find.byKey(ValueKey(key)), value);
      expect(find.text('No courses yet'), findsOneWidget);
      await tap('Add course');
      for (final entry in {
        'code': 'CS101',
        'title': 'Computing',
        'term': 'Fall',
        'instructor': 'Dr Lee',
        'color': '#123456',
      }.entries) {
        await input('course-${entry.key}', entry.value);
      }
      await tap('Save course');
      final course = store.records.whereType<CourseDocument>().single;
      await tap('CS101 · Computing');
      expect(find.text('No linked assignments'), findsOneWidget);
      expect(find.text('No exams for this course yet.'), findsOneWidget);

      await tap('Add assignment');
      await input('assignment-title', 'Design report');
      final due = find.descendant(
        of: find.byKey(const ValueKey('assignment-due')),
        matching: find.byType(TextFormField),
      );
      final create = find.widgetWithText(FilledButton, 'Create assignment');
      await _enter(t, due, '2026-02-29');
      await tapVisible(t, create);
      expect(find.text('Enter a valid date as YYYY-MM-DD.'), findsOneWidget);
      expect(store.writes, 1);
      expect(store.records.whereType<TaskDocument>(), isEmpty);
      await _enter(t, due, '2026-12-12');
      await tapVisible(t, create);
      final assignment = store.records.whereType<TaskDocument>().single;
      expect(assignment.courseId, course.metadata.id);
      expect(assignment.dueDate, '2026-12-12');
      expect(
        find.byKey(ValueKey('course-assignment-${assignment.metadata.id}')),
        findsOneWidget,
      );

      await tap('Add exam');
      await input('exam-date', '2026-12-15');
      await input('exam-time', '24:00');
      await input('exam-duration', '0');
      await input('exam-location', '   ');
      await tap('Save exam');
      expect(
        find.text('Enter a valid time as HH:mm (00:00–23:59).'),
        findsOneWidget,
      );
      expect(find.text('Enter the exam location.'), findsOneWidget);
      expect(
        find.text('Enter a positive whole number of minutes.'),
        findsOneWidget,
      );
      expect(store.records.whereType<CalendarDocument>(), isEmpty);
      expect(store.writes, 2);
      await input('exam-time', '23:30');
      await input('exam-duration', '90');
      await input('exam-location', 'Hall A');
      await tap('Save exam');
      final exam = store.records.whereType<CalendarDocument>().single;
      expect(exam.isExam, isTrue);
      expect(exam.sourceId, course.metadata.id);
      expect(exam.endsAt, DateTime.utc(2026, 12, 15, 23));
      expect(find.text('90 min · Hall A'), findsOneWidget);
      await tap('Tasks');
      await tap('All dates');
      expect(find.text('Design report'), findsOneWidget);
      expect(store.writes, 3);
    },
  );

  testWidgets(
    'UC-03 editing and completing an assignment preserves its course',
    (t) async {
      viewport(t, const Size(900, 1600));
      DocumentMetadata meta(String id) =>
          DocumentMetadata(id: id, ownerId: 'alice');
      final course = CourseDocument(
        metadata: meta('cs'),
        code: 'CS101',
        title: 'Computing',
        term: 'Fall',
      );
      final assignment = const AssignmentDraft(
        title: 'Draft',
        dueDate: '2026-12-12',
      ).document(meta('report'), course);
      final tasks = InMemoryTaskRepository([
        assignment.toDomain(),
      ], clock: () => _friday);
      await _open(t, '/campus/tasks/report', [
        taskRepositoryProvider.overrideWithValue(tasks),
      ]);
      await tapVisible(t, action('Edit task'));
      await _enter(t, task_form.field('Task title'), 'Final report');
      await tapVisible(t, action('Save changes'));
      await tapVisible(t, action('Mark complete'));
      expect(find.text('Reopen task'), findsOneWidget);
      final saved = (await tasks.fetchTasks(TaskMode.campus)).single;
      expect(saved.id, 'report');
      expect(saved.courseId, course.metadata.id);
      expect(saved.title, 'Final report');
      expect(saved.isCompleted, isTrue);
      expect(saved.completedAt, _friday);
    },
  );

  testWidgets(
    'UC-04 empty planner, new task, invalid range, overlap decision and reload',
    (t) async {
      viewport(t, const Size(900, 1700));
      final tasks = InMemoryTaskRepository([], clock: () => _friday);
      Future<void> open() => _open(t, '/personal/planner', [
        taskRepositoryProvider.overrideWithValue(tasks),
      ]);
      Future<void> tap(String label) => tapVisible(t, find.text(label));
      await open();
      expect(find.text('No tasks scheduled'), findsOneWidget);
      expect(
        find.text('No unplanned tasks. Add a task to get started.'),
        findsOneWidget,
      );
      await tap('Add task');
      await _enter(t, task_form.field('Task title'), 'Read');
      await _enter(t, task_form.field('Due date (optional)'), '2026-12-10');
      await tapVisible(t, action('Create task'));
      router(t).go('/personal/planner');
      await t.pumpAndSettle();
      await tap('Schedule');
      await _enter(t, _field('Start time'), '09:00');
      await _enter(t, _field('End time'), '09:00');
      await tap('Save plan');
      expect(find.text('End must be later than start.'), findsOneWidget);
      expect((await tasks.fetchTasks(_personal)).single.startsAt, isNull);

      // An event arriving after the editor opened must still trigger review.
      final call = await tasks.createTask(
        mode: _personal,
        title: 'Call',
        startsAt: DateTime.utc(2026, 12, 4, 9, 30),
        endsAt: DateTime.utc(2026, 12, 4, 10, 30),
      );
      await _enter(t, _field('End time'), '10:00');
      await tap('Save plan');
      expect(find.text('Schedule conflict'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Call'),
        ),
        findsOneWidget,
      );
      await tap('Adjust time');
      expect(
        (await tasks.fetchTasks(_personal))
            .singleWhere((e) => e.title == 'Read')
            .startsAt,
        isNull,
      );
      await tap('Save plan');
      await tap('Keep both');
      await open();
      expect(find.text('1 schedule conflict'), findsOneWidget);
      expect(find.text('2026-12-04 09:00 – 2026-12-04 10:00'), findsOneWidget);
      final saved = await tasks.fetchTasks(_personal);
      expect(saved, hasLength(2));
      expect(saved.singleWhere((e) => e.title == 'Read').dueDate, '2026-12-10');
      expect(saved.singleWhere((e) => e.id == call.id).startsAt, call.startsAt);
    },
  );

  testWidgets(
    'UC-05 create a weekday habit, reject a rest day and count a double tap once',
    (t) async {
      viewport(t, const Size(900, 1700));
      final habits = InMemoryHabitRepository('alice');
      final logs = ControlledProgress(habits);
      Future<void> open() => _open(t, '/personal/habits', [
        personalHabitRepositoryProvider.overrideWithValue(habits),
        habitCompletionRepositoryProvider.overrideWithValue(logs),
      ]);
      Future<void> tap(String label) => tapVisible(t, find.text(label));
      await open();
      expect(find.textContaining('No habits yet'), findsOneWidget);
      await tap('Add habit');
      await _enter(t, _field('Habit title'), 'Stretch');
      await tapVisible(t, find.byType(DropdownButtonFormField<String>));
      await tapVisible(t, find.text('Selected weekdays').last);
      for (final day in ['Tue', 'Wed', 'Thu', 'Sat', 'Sun']) {
        await tapVisible(t, find.widgetWithText(FilterChip, day));
      }
      await _enter(t, _field('Start date'), '2026-11-30');
      await tapVisible(t, find.widgetWithText(FilledButton, 'Create habit'));
      final habit = (await habits.list(_personal)).single;
      expect(habit.weekdays, [DateTime.monday, DateTime.friday]);
      expect(find.text('Current streak: 0 scheduled days'), findsOneWidget);
      await _enter(t, _field('Completion date'), '2026-12-03');
      expect(
        find.text('This habit is not scheduled on that date.'),
        findsOneWidget,
      );
      expect(logs.writes, 0);
      await _enter(t, _field('Completion date'), '2026-11-30');
      await tap('Mark complete');
      await tap('Use today');
      expect(find.text('Current streak: 1 scheduled day'), findsOneWidget);
      final gate = logs.gate = Completer<void>();
      final mark = find.text('Mark complete');
      await t.ensureVisible(mark);
      await t.pumpAndSettle();
      await t.tap(mark);
      await t.tap(mark);
      await t.pump();
      expect(find.text('Saving completion…'), findsOneWidget);
      expect(logs.writes, 2);
      gate.complete();
      await t.pumpAndSettle();
      expect(logs.writes, 2);
      await open();
      expect(find.text('Completed on 2026-12-04'), findsOneWidget);
      expect(find.text('Current streak: 2 scheduled days'), findsOneWidget);
      expect(
        (await logs.list(habit.metadata.id)).map((log) => log.date),
        unorderedEquals(['2026-11-30', '2026-12-04']),
      );
    },
  );
}
