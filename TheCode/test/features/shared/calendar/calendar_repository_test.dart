import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/data/planning_calendar_repository.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar_repository.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/planning/application/planning_revision.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/planning_store.dart';

class SnapshotCalendar implements CalendarRepository {
  SnapshotCalendar(this.ownerId, this.source);
  @override
  final String ownerId;
  final Future<PlanningRecords> Function() source;
  @override
  Future<PlanningRecords> read(TaskMode mode) => source();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('owner-bound read filters mode and missing profile is an error; calendar never writes', () async {
    final store = ControlledPlanningStore();
    final repository = PlanningCalendarRepository(
      firestorePlanningRepositories(store),
    );
    final campus = await repository.read(TaskMode.campus);
    final personal = await repository.read(TaskMode.personal);
    expect(campus.ownerId, 'alice');
    expect(campus.habits, isEmpty);
    expect(personal.tasks.single.mode, TaskMode.personal);
    expect(personal.meetings, isEmpty);
    expect(store.writes, 0);
    store.records.removeWhere((r) => r.kind == DocumentKind.user);
    await expectLater(
      repository.read(TaskMode.campus),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.notFound,
        ),
      ),
    );
  });
  test('view changes reuse snapshots, writes refresh only their mode and selection survives refresh', () async {
    final store = ControlledPlanningStore();
    final container = ProviderContainer(
      overrides: [
        calendarRepositoryProvider.overrideWithValue(
          PlanningCalendarRepository(firestorePlanningRepositories(store)),
        ),
        appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 1)),
      ],
    );
    addTearDown(container.dispose);
    for (final mode in TaskMode.values) {
      container.listen(calendarPageProvider(mode), (_, _) {});
      await container.read(calendarPageProvider(mode).future);
    }
    final campusReads = store.reads[TaskMode.campus],
        personalReads = store.reads[TaskMode.personal];
    container
        .read(calendarSelectionProvider(TaskMode.campus).notifier)
        .select(DateTime.utc(2026, 12, 3), CalendarView.day);
    await container.read(calendarPageProvider(TaskMode.campus).future);
    expect(store.reads[TaskMode.campus], campusReads);
    container
        .read(planningRevisionProvider(TaskMode.campus).notifier)
        .changed();
    final page = await container.read(
      calendarPageProvider(TaskMode.campus).future,
    );
    expect(page.selection.date, DateTime.utc(2026, 12, 3));
    expect(page.selection.view, CalendarView.day);
    expect(store.reads[TaskMode.campus], greaterThan(campusReads!));
    expect(store.reads[TaskMode.personal], personalReads);
    expect(store.writes, 0);
  });
  test('foreign snapshot rejected and late response cannot replace the next account', () async {
    final pending = Completer<PlanningRecords>();
    final container = ProviderContainer(
      overrides: [
        calendarRepositoryProvider.overrideWithValue(
          SnapshotCalendar('alice', () => pending.future),
        ),
        appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3)),
      ],
    );
    addTearDown(container.dispose);
    final provider = calendarPageProvider(TaskMode.campus);
    container.listen(provider, (_, _) {});
    container
        .read(calendarSelectionProvider(TaskMode.campus).notifier)
        .select(DateTime.utc(2025, 1, 1), CalendarView.week);
    container.updateOverrides([
      calendarRepositoryProvider.overrideWithValue(
        SnapshotCalendar(
          'bob',
          () async => PlanningRecords(ownerId: 'bob', timeZone: 'UTC'),
        ),
      ),
      appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3)),
    ]);
    final bob = await container.read(provider.future);
    expect(bob.selection.date, DateTime.utc(2026, 12, 3));
    pending.complete(
      PlanningRecords(ownerId: 'alice', timeZone: 'Africa/Cairo'),
    );
    await container.pump();
    expect(container.read(provider).requireValue.timeZone, 'UTC');
    container.updateOverrides([
      calendarRepositoryProvider.overrideWithValue(
        SnapshotCalendar(
          'bob',
          () async => PlanningRecords(ownerId: 'alice', timeZone: 'UTC'),
        ),
      ),
      appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3)),
    ]);
    await expectLater(
      container.read(provider.future),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.forbidden,
        ),
      ),
    );
  });
}
