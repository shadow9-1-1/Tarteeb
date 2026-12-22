import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/domain/schedule_conflicts.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/presentation/calendar_screen.dart';
import 'package:tarteeb/features/shared/calendar/presentation/calendar_views.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'calendar_repository_test.dart';
import 'calendar_test.dart';

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<ProviderContainer> mount(
  WidgetTester tester,
  Future<PlanningRecords> Function() source, {
  Stream<AccountSettingsState>? preferences,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        calendarRepositoryProvider.overrideWithValue(
          SnapshotCalendar('alice', source),
        ),
        appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 12)),
        if (preferences != null)
          accountSettingsStateProvider.overrideWith((ref) => preferences),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              CalendarScreen(
                mode: TaskMode.campus,
                busyEntries: (records, start, end) =>
                    CampusSchedule(records).between(start, end),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return ProviderScope.containerOf(tester.element(find.byType(CalendarScreen)));
}

void main() {
  testWidgets('all views show the same deadline and navigation is reversible', (
    tester,
  ) async {
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      tasks: [
        task('Visible deadline', date: '2026-12-03'),
        task('Other mode', date: '2026-12-03', mode: TaskMode.personal),
      ],
    );
    final container = await mount(tester, () async => records);
    await tester.pumpAndSettle();
    for (final label in ['Day', 'Week', 'Month']) {
      await tap(tester, find.widgetWithText(ChoiceChip, label));
      expect(
        tester
            .widgetList<CalendarEntryCard>(find.byType(CalendarEntryCard))
            .map((c) => c.entry.id),
        ['Visible deadline'],
      );
      expect(find.text('Other mode'), findsNothing);
    }
    await tap(tester, find.byTooltip('Next month'));
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.text('No events in this period'), findsOneWidget);
    await tap(tester, find.byTooltip('Previous month'));
    expect(
      container
          .read(calendarPageProvider(TaskMode.campus))
          .requireValue
          .selection
          .date,
      DateTime.utc(2026, 12, 3),
    );
    await tap(tester, find.text('Go to date'));
    await tap(tester, find.text('Cancel'));
    expect(
      container
          .read(calendarPageProvider(TaskMode.campus))
          .requireValue
          .selection
          .date,
      DateTime.utc(2026, 12, 3),
    );
    await tap(tester, find.byTooltip('Next month'));
    await tap(tester, find.text('Today'));
    expect(find.text('December 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('loading, safe failure, explicit retry and empty states', (
    tester,
  ) async {
    final pending = Completer<PlanningRecords>();
    var calls = 0;
    await mount(
      tester,
      () => ++calls == 1
          ? pending.future
          : Future.value(PlanningRecords(ownerId: 'alice', timeZone: 'UTC')),
    );
    await tester.pump();
    expect(find.text('Loading calendar'), findsOneWidget);
    pending.completeError(StateError('PRIVATE BACKEND'));
    await tester.pumpAndSettle();
    expect(find.textContaining('PRIVATE'), findsNothing);
    expect(
      find.text('Calendar could not be loaded. Please try again.'),
      findsOneWidget,
    );
    await tap(tester, find.text('Retry calendar'));
    expect(calls, 2);
    expect(find.text('No events in this period'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'preference changes keep selected date-only deadline and move timed entry',
    (tester) async {
      final preferences = StreamController<AccountSettingsState>();
      final container = await mount(
        tester,
        () async => PlanningRecords(
          ownerId: 'alice',
          timeZone: 'UTC',
          tasks: [
            task('Date only', date: '2026-12-03'),
            task('Timed', due: DateTime.utc(2026, 12, 3, 0, 30)),
          ],
        ),
        preferences: preferences.stream,
      );
      await tester.pumpAndSettle();
      await tap(tester, find.widgetWithText(ChoiceChip, 'Day'));
      expect(find.byType(CalendarEntryCard), findsNWidgets(2));
      preferences.add(
        const AccountSettingsState(
          AccountSettingsStatus.ready,
          settings: AppSettings(timeZone: 'Pacific/Honolulu'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        container
            .read(calendarPageProvider(TaskMode.campus))
            .requireValue
            .selection
            .date,
        DateTime.utc(2026, 12, 3),
      );
      expect(
        tester
            .widget<CalendarEntryCard>(find.byType(CalendarEntryCard))
            .entry
            .id,
        'Date only',
      );
      expect(find.text('Time zone: Pacific/Honolulu'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      unawaited(preferences.close());
    },
  );
  for (final size in [const Size(320, 568), const Size(1000, 900)]) {
    for (final scale in [1.0, 3.0]) {
      testWidgets('calendar readable at $size and text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await mount(
          tester,
          () async => PlanningRecords(
            ownerId: 'alice',
            timeZone: 'UTC',
            tasks: [
              task(
                'Long calendar task title that wraps over multiple lines',
                date: '2026-12-03',
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        for (final label in ['Day', 'Week', 'Month']) {
          await tap(tester, find.widgetWithText(ChoiceChip, label));
          expect(tester.takeException(), isNull);
          expect(find.byType(CalendarEntryCard), findsOneWidget);
        }
      });
    }
  }
}
