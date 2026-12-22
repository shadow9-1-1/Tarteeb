import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/presentation/course_detail_screen.dart';
import 'package:tarteeb/features/campus/presentation/meeting_dialog.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/course_details.dart';
import '../../support/planning_store.dart';

void main() {
  late ControlledPlanningStore store;
  setUp(() {
    store = ControlledPlanningStore();
    store.records.removeWhere((r) => r is MeetingDocument);
  });

  Future<ProviderContainer> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(store),
          ),
          appClockProvider.overrideWithValue(() => courseNow),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [CourseDetailScreen(courseId: 'course-1')],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(CourseDetailScreen)),
      listen: false,
    );
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final finder = find.text(label).last;
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String field, String value) async {
    final finder = find.byKey(ValueKey('meeting-$field'));
    await tester.ensureVisible(finder);
    await tester.enterText(finder, value);
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester) async {
    await tap(tester, 'Add meeting');
    await tap(tester, 'Lab');
    await tap(tester, 'Mon');
    await enter(tester, 'start', '09:15');
    await enter(tester, 'end', '10:30');
    await enter(tester, 'until', '2026-12-31');
    await enter(tester, 'room', ' B12 ');
  }

  testWidgets(
    'warns for a later occurrence, preserves edits and allows an explicit overlap',
    (tester) async {
      store.records.add(
        CalendarDocument(
          metadata: DocumentMetadata(id: 'review', ownerId: 'alice'),
          mode: TaskMode.campus,
          title: 'Project review',
          timeZone: 'UTC',
          startsAt: DateTime.utc(2026, 12, 28, 8),
          endsAt: DateTime.utc(2026, 12, 28, 9),
        ),
      );
      await mount(tester);
      await fill(tester);
      await tap(tester, 'Save meeting');
      expect(
        find.text('2026-12-28 10:00–10:30 · Africa/Cairo'),
        findsOneWidget,
      );
      expect(find.text('Project review'), findsOneWidget);
      expect(store.writes, 0);
      await tap(tester, 'Adjust time');
      expect(find.text('09:15'), findsOneWidget);
      await enter(tester, 'end', '10:00');
      await tap(tester, 'Save meeting');
      expect(store.writes, 1);
      await tap(tester, 'Edit meeting');
      await enter(tester, 'end', '10:30');
      await tap(tester, 'Save meeting');
      await tap(tester, 'Keep both');
      expect(store.writes, 2);
      expect(store.records.whereType<MeetingDocument>().single.endMinute, 630);
    },
  );

  testWidgets(
    'add, reload, edit and archive retain one meeting ID and refresh upcoming events',
    (tester) async {
      await mount(tester);
      expect(find.textContaining('No weekly meetings yet'), findsOneWidget);
      await fill(tester);
      await tap(tester, 'Save meeting');
      expect(find.text('Monday · 09:15–10:30'), findsOneWidget);
      expect(find.text('Lab · B12'), findsOneWidget);
      expect(find.text('SWAPD402 · Lab'), findsOneWidget);
      final initial = store.records.whereType<MeetingDocument>().single;
      expect(initial.courseId, 'course-1');
      expect(initial.validFrom, '2026-12-04');
      expect(initial.timeZone, 'Africa/Cairo');
      await tap(tester, 'Refresh');
      await tap(tester, 'Edit meeting');
      expect(
        find.descendant(
          of: find.byType(MeetingDialog),
          matching: find.text('B12'),
        ),
        findsOneWidget,
      );
      await tap(tester, 'Tutorial');
      await tap(tester, 'Tue');
      await enter(tester, 'end', '11:45');
      await tap(tester, 'Save meeting');
      final edited = store.records.whereType<MeetingDocument>().single;
      expect(edited.metadata.id, initial.metadata.id);
      expect(edited.meetingKind, MeetingKind.tutorial);
      expect(find.text('Tuesday · 09:15–11:45'), findsOneWidget);
      expect(find.text('SWAPD402 · Tutorial'), findsOneWidget);
      await tap(tester, 'Archive meeting');
      await tap(tester, 'Cancel');
      expect(store.writes, 2);
      await tap(tester, 'Archive meeting');
      await tap(tester, 'Archive');
      expect(
        store.records.whereType<MeetingDocument>().single.archived,
        isTrue,
      );
      expect(find.text('SWAPD402 · Tutorial'), findsNothing);
      expect(find.textContaining('No weekly meetings yet'), findsOneWidget);
    },
  );

  testWidgets(
    'bad time and empty recurrence are blocked, a failed write preserves the draft',
    (tester) async {
      await mount(tester);
      await fill(tester);
      await enter(tester, 'end', '09:15');
      await enter(tester, 'until', '2026-12-05');
      await tap(tester, 'Save meeting');
      expect(find.text('End time must be after start time.'), findsOneWidget);
      expect(
        find.textContaining('Include at least one Monday'),
        findsOneWidget,
      );
      expect(store.writes, 0);
      await enter(tester, 'end', '10:15');
      await enter(tester, 'until', '2026-12-07');
      store.writeError = const RepositoryFailure(FailureKind.network);
      await tap(tester, 'Save meeting');
      expect(find.textContaining('Your changes are not saved'), findsOneWidget);
      expect(find.text(' B12 '), findsOneWidget);
      store.writeError = null;
      store.writeGate = Completer<void>();
      await tap(tester, 'Save meeting');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Please wait…'),
            )
            .onPressed,
        isNull,
      );
      expect(store.writes, 2);
      store.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(MeetingDialog), findsNothing);
      expect(find.text('Monday · 09:15–10:15'), findsOneWidget);
    },
  );

  testWidgets(
    'edits retain the series zone and reconcile a committed write without resubmitting',
    (tester) async {
      final original = MeetingDocument(
        metadata: DocumentMetadata(id: 'legacy', ownerId: 'alice'),
        courseId: 'course-1',
        title: 'Evening seminar',
        meetingKind: MeetingKind.lecture,
        weekday: 4,
        startMinute: 1380,
        endMinute: 1440,
        timeZone: 'UTC',
        validFrom: '2026-12-01',
        validUntil: '2026-12-31',
      );
      store.records.add(original);
      await mount(tester);
      await tap(tester, 'Edit meeting');
      expect(find.text('24:00'), findsOneWidget);
      await enter(tester, 'room', 'Hall 2');
      store.writeError = const RepositoryFailure(
        FailureKind.network,
        writeMayHaveCommitted: true,
      );
      await tap(tester, 'Save meeting');
      store.records
        ..remove(original)
        ..add(
          PlanningDocument.fromFields(original.metadata, original.kind, {
            ...original.fields,
            'room': 'Hall 2',
          }),
        );
      await tap(tester, 'Check saved meeting');
      expect(find.byType(MeetingDialog), findsNothing);
      expect(store.writes, 1);
      expect(find.text('Evening seminar · Lecture · Hall 2'), findsOneWidget);
      expect(find.text('2026-12-01 to 2026-12-31 · UTC'), findsOneWidget);
    },
  );

  testWidgets('uncertain saves check the exact ID before allowing retry', (
    tester,
  ) async {
    await mount(tester);
    await fill(tester);
    store.writeError = const RepositoryFailure(
      FailureKind.timeout,
      writeMayHaveCommitted: true,
    );
    await tap(tester, 'Save meeting');
    expect(find.text('Save meeting'), findsNothing);
    store.writeError = null;
    await tap(tester, 'Check saved meeting');
    expect(store.writes, 1);
    await tap(tester, 'Save meeting');
    expect(
      store.records.whereType<MeetingDocument>().single.metadata.id,
      'new-record',
    );
  });

  testWidgets(
    'account switch hides the draft and prevents saving into another account',
    (tester) async {
      final container = await mount(tester);
      await fill(tester);
      final other = ControlledPlanningStore('bob');
      container.updateOverrides([
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(other),
        ),
        appClockProvider.overrideWithValue(() => courseNow),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Session changed'), findsOneWidget);
      expect(find.text(' B12 '), findsNothing);
      expect(store.writes + other.writes, 0);
    },
  );

  testWidgets('editor scrolls on a narrow screen with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(tester);
    await tap(tester, 'Add meeting');
    await tap(tester, 'Save meeting');
    expect(tester.takeException(), isNull);
    await tap(tester, 'Cancel');
    expect(store.writes, 0);
  });
}
