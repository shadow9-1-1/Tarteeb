import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/presentation/study_slots_screen.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/navigation.dart';
import '../../support/planning_store.dart';

void main() {
  late ControlledPlanningStore store;
  final now = DateTime.utc(2026, 12, 7, 5);
  setUp(() {
    store = ControlledPlanningStore();
  });

  Future<void> mount(
    WidgetTester tester, {
    String? course,
    bool live = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(store),
          ),
          liveDashboardEnabledProvider.overrideWithValue(live),
          appClockProvider.overrideWithValue(() => now),
          appNowProvider.overrideWith((ref) => Stream.value(now)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [StudySlotsScreen(courseId: course)],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'hours and duration filter locally, cancel is read-only, confirmed slot refreshes',
    (tester) async {
      await mount(tester, course: 'course-1');
      expect(find.text('08:00 – 08:25'), findsWidgets);
      expect(find.text('10:30 – 10:55'), findsOneWidget);
      final reads = store.reads[TaskMode.campus];
      Future<void> enter(String label, String value) async {
        await tester.enterText(find.byKey(ValueKey('slot-$label')), value);
        await tester.pumpAndSettle();
      }

      await enter('Minutes', '0');
      expect(find.text('Enter 1 to 180 whole minutes.'), findsOneWidget);
      expect(find.text('Review slot'), findsNothing);
      await enter('Minutes', '30');
      await enter('From', '09:00');
      expect(find.text('10:30 – 11:00'), findsOneWidget);
      expect(store.reads[TaskMode.campus], reads);
      expect(store.reads[TaskMode.personal], isNull);
      await tapVisible(tester, find.text('Review slot').first);
      expect(find.text('2026-12-07'), findsOneWidget);
      expect(find.text('10:30'), findsOneWidget);
      expect(find.textContaining('Add one study session'), findsOneWidget);
      expect(find.textContaining('11:00 UTC+02:00'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('study-duration')),
        '15',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('10:45 UTC+02:00'), findsOneWidget);
      expect(find.textContaining('11:00 UTC+02:00'), findsNothing);
      expect(store.writes, 0);
      await tapVisible(tester, find.text('Cancel'));
      expect(store.writes, 0);
      await tapVisible(tester, find.text('Review slot').first);
      await tapVisible(tester, find.text('Save study session'));
      expect(store.writes, 1);
      final saved = store.records.whereType<CalendarDocument>().singleWhere(
        (e) => e.isStudySession,
      );
      expect(saved.sourceId, 'course-1');
      expect(saved.startsAt, DateTime.utc(2026, 12, 7, 8, 30));
      expect(saved.durationMinutes, 30);
      expect(find.text('11:00 – 11:30'), findsOneWidget);
    },
  );

  for (final keep in [false, true]) {
    testWidgets(
      'FR-I01 occupied suggestion needs explicit confirmation (keep=$keep)',
      (tester) async {
        await mount(tester);
        await tapVisible(tester, find.text('Review slot').first);
        store.records.add(
          CalendarDocument(
            metadata: DocumentMetadata(id: 'late', ownerId: 'alice'),
            mode: TaskMode.campus,
            title: 'Conference',
            startsAt: now,
            endsAt: now.add(const Duration(days: 8)),
            timeZone: 'UTC',
          ),
        );
        await tapVisible(tester, find.text('Save study session'));
        expect(find.text('Schedule conflict'), findsOneWidget);
        expect(find.text('Conference'), findsOneWidget);
        expect(store.writes, 0);
        if (keep) {
          await tapVisible(tester, find.text('Keep both'));
          expect(store.writes, 1);
          expect(
            store.records.whereType<CalendarDocument>().where(
              (e) => e.isStudySession,
            ),
            hasLength(1),
          );
        } else {
          await tapVisible(tester, find.text('Adjust time'));
          expect(store.writes, 0);
          await tapVisible(tester, find.text('Cancel'));
        }
        expect(find.textContaining('No free slots'), findsOneWidget);
      },
    );
  }

  testWidgets('a course archived during review cannot take a new booking', (
    tester,
  ) async {
    await mount(tester);
    await tapVisible(tester, find.text('Review slot').first);
    store.records.removeWhere((d) => d is CourseDocument);
    await tapVisible(tester, find.text('Save study session'));
    expect(find.textContaining('no longer available'), findsOneWidget);
    expect(store.writes, 0);
  });

  testWidgets('retry and choose an existing course when a link is stale', (
    tester,
  ) async {
    store.readError = const RepositoryFailure(FailureKind.network);
    await mount(tester, course: 'removed');
    expect(find.text('Review slot'), findsNothing);
    store.readError = null;
    await tapVisible(tester, find.text('Retry'));
    expect(find.textContaining('Course unavailable'), findsOneWidget);
    expect(find.text('Review slot'), findsNothing);
    await tapVisible(tester, find.byType(DropdownButtonFormField<String>));
    await tapVisible(tester, find.textContaining('SWAPD402').last);
    expect(find.text('Review slot'), findsWidgets);
    expect(store.writes, 0);
  });

  testWidgets('suggestions without courses cannot be booked', (tester) async {
    store.records.removeWhere((r) => r is CourseDocument);
    await mount(tester);
    expect(find.textContaining('Add a course'), findsOneWidget);
    expect(find.text('Review slot'), findsNothing);
    expect(find.text('08:00 – 08:25'), findsNWidgets(7));
  });

  testWidgets('no user queries in preview', (tester) async {
    await mount(tester, live: false);
    expect(store.reads, isEmpty);
    expect(find.textContaining('Sign in'), findsOneWidget);
  });
}
