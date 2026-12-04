import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/presentation/campus_reminders_screen.dart';
import 'package:tarteeb/features/campus/presentation/course_detail_screen.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/data/planning_calendar_repository.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/reminders/application/reminder_controller.dart';
import 'package:tarteeb/features/shared/reminders/presentation/reminder_lifecycle.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/campus_reminders.dart';
import '../../support/planning_store.dart';
import '../../support/reminders.dart';

void main() {
  late ReminderController controller;
  late MemoryReminders preferences;
  late FakeNotifications device;
  Future<ProviderContainer> mount(
    WidgetTester tester,
    ControlledPlanningStore store, {
    bool pending = false,
    bool dark = false,
    String location = '/campus/reminders',
  }) async {
    preferences = MemoryReminders();
    device = FakeNotifications();
    final repositories = firestorePlanningRepositories(store);
    final sources = PlanningCalendarRepository(repositories);
    controller = ReminderController(
      preferences,
      device,
      clock: () => campusReminderNow,
    );
    addTearDown(controller.dispose);
    await controller.configure(
      owner: store.ownerId,
      enabled: true,
      timeZone: 'Africa/Cairo',
      sources: sources,
    );
    final container = ProviderContainer(
      overrides: [
        persistentTasksEnabledProvider.overrideWithValue(true),
        planningRepositoriesProvider.overrideWithValue(repositories),
        calendarRepositoryProvider.overrideWithValue(sources),
        reminderControllerProvider.overrideWithValue(controller),
        appClockProvider.overrideWithValue(() => campusReminderNow),
        appNowProvider.overrideWith((ref) => Stream.value(campusReminderNow)),
      ],
    );
    addTearDown(container.dispose);
    Widget page(Widget child) =>
        Scaffold(body: CustomScrollView(slivers: [child]));
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/campus/reminders',
          builder: (_, _) => page(const CampusRemindersScreen()),
        ),
        GoRoute(
          path: '/campus/courses/course',
          builder: (_, _) => page(const CourseDetailScreen(courseId: 'course')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          theme: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          builder: (context, child) => ReminderLifecycle(
            owner: store.ownerId,
            enabled: true,
            timeZone: 'Africa/Cairo',
            child: child!,
          ),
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

  Finder row(String key) => find.byKey(ValueKey('campus-reminder-$key'));
  Finder action(String key, String label) =>
      find.descendant(of: row(key), matching: find.text(label));
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  const assignment = 'campus/task/assignment/';
  const exam = 'campus/calendar/exam/';
  const lecture = 'campus/meeting/class/2026-12-08';
  testWidgets(
    'each Campus source schedules locally; edits reuse IDs and acknowledged archival cancels automatically',
    (tester) async {
      final store = campusReminderStore();
      final container = await mount(tester, store);
      for (final key in [assignment, exam, lecture]) {
        await tap(tester, action(key, 'Save reminder'));
        expect(action(key, 'Scheduled on this device'), findsOneWidget);
      }
      expect(device.alarms, hasLength(3));
      expect(device.requests, 3);
      expect(find.text('Personal task'), findsNothing);
      expect(find.text('Generic task'), findsNothing);
      final classId = controller.state.reminders[lecture]!.alarmId;
      await tap(
        tester,
        find.descendant(
          of: row(lecture),
          matching: find.byType(DropdownButtonFormField<int>),
        ),
      );
      await tap(tester, find.text('5 minutes before').last);
      await tap(tester, action(lecture, 'Update reminder'));
      expect(controller.state.reminders[lecture]!.alarmId, classId);
      expect(device.alarms[classId]!.$1, DateTime.utc(2026, 12, 8, 11, 55));
      await tap(tester, action(exam, 'Remove reminder'));
      expect(device.alarms, hasLength(2));
      final task = store.records.whereType<TaskDocument>().singleWhere(
        (t) => t.metadata.id == 'assignment',
      );
      final archived = PlanningDocument.fromFields(task.metadata, task.kind, {
        ...task.fields,
        'archived': true,
      }) as TaskDocument;
      final mutationSubscription = container.listen(
        planningTasks.mutations(TaskMode.campus),
        (_, _) {},
      );
      addTearDown(mutationSubscription.close);
      final receipt = await container
          .read(planningTasks.mutations(TaskMode.campus).notifier)
          .update(archived);
      expect(receipt, isNotNull);
      await tester.pumpAndSettle();
      expect(controller.state.reminders.containsKey(assignment), isFalse);
      expect(device.alarms.keys, [classId]);
      expect(row(assignment), findsNothing);
    },
  );
  testWidgets('course detail exposes assignment, exam and class controls', (
    tester,
  ) async {
    await mount(
      tester,
      campusReminderStore(),
      location: '/campus/courses/course',
    );
    for (final source in [assignment, exam, lecture]) {
      final control = find.byKey(ValueKey('alice/$source'));
      expect(control, findsOneWidget);
      await tap(
        tester,
        find.descendant(of: control, matching: find.text('Save reminder')),
      );
    }
    expect(device.alarms, hasLength(3));
  });
  testWidgets(
    'permission denial retains exam intent; retry schedules it and pending saves disable duplicate taps',
    (tester) async {
      await mount(tester, campusReminderStore());
      device.allowed = false;
      await tap(tester, action(exam, 'Save reminder'));
      expect(find.textContaining('Permission denied.'), findsOneWidget);
      expect(preferences.items, hasLength(1));
      expect(device.alarms, isEmpty);
      device.allowed = true;
      device.scheduleGate = Completer<void>();
      await tap(tester, action(exam, 'Update reminder'));
      expect(
        tester
            .widget<OutlinedButton>(
              find.ancestor(
                of: action(exam, 'Updating reminder'),
                matching: find.byType(OutlinedButton),
              ),
            )
            .onPressed,
        isNull,
      );
      device.scheduleGate!.complete();
      await tester.pumpAndSettle();
      expect(action(exam, 'Scheduled on this device'), findsOneWidget);
      expect(device.alarms, hasLength(1));
      expect(preferences.items, hasLength(1));
    },
  );
  testWidgets(
    'loading, failed reads with retry and empty eligible sources remain distinct',
    (tester) async {
      final store = campusReminderStore()..readGate = Completer<void>();
      await mount(tester, store, pending: true);
      expect(find.text('Loading Campus reminders'), findsOneWidget);
      store.readError = StateError('Private source failure');
      store.readGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      expect(find.textContaining('Private source failure'), findsNothing);
      store.readError = null;
      patchCampusRecord(store, DocumentKind.course, 'course', {
        'archived': true,
      });
      await tap(tester, find.text('Retry'));
      expect(
        find.text('No upcoming assignment deadlines for active courses.'),
        findsOneWidget,
      );
      expect(
        find.text('No upcoming course-linked exams or events.'),
        findsOneWidget,
      );
      expect(
        find.text('No upcoming classes in this week for active courses.'),
        findsOneWidget,
      );
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'Campus reminder controls scroll and wrap at 320px / 3x, dark=$dark',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        tester.platformDispatcher.textScaleFactorTestValue = 3;
        addTearDown(() => tester.binding.setSurfaceSize(null));
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await mount(tester, campusReminderStore(), dark: dark);
        await tap(
          tester,
          find.descendant(
            of: row(lecture),
            matching: find.byType(DropdownButtonFormField<int>),
          ),
        );
        await tap(tester, find.text('5 minutes before').last);
        await tap(tester, action(lecture, 'Save reminder'));
        expect(action(lecture, 'Scheduled on this device'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
