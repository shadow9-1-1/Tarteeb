import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/planning_composition.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/personal/application/habit_providers.dart';
import 'package:tarteeb/features/personal/application/time_block_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_repository.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/personal/presentation/personal_schedule_warning.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/tasks/presentation/task_editor_screen.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' as flow;
import '../../support/navigation.dart';

class DelayedBlocks extends InMemoryTimeBlockRepository {
  DelayedBlocks() : super('demo');
  final gate = Completer<void>();
  int attempts = 0;
  @override
  Future<WriteAcknowledgement> create(CalendarDocument document) async {
    attempts++;
    await gate.future;
    if (attempts == 1) throw const RepositoryFailure(FailureKind.network);
    return super.create(document);
  }
}

Future<ProviderContainer> mount(
  WidgetTester tester, {
  InMemoryTimeBlockRepository Function()? blocks,
}) async {
  final navigation = testNavigation(auth: TestAuthSession(authenticated: true));
  await navigation.initialize();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appClockProvider.overrideWithValue(() => DateTime.utc(2028, 2, 29, 12)),
        taskRepositoryProvider.overrideWithValue(InMemoryTaskRepository([])),
        personalHabitRepositoryProvider.overrideWithValue(
          InMemoryHabitRepository('demo'),
        ),
        calendarRepositoryProvider.overrideWith(composeCalendarRepository),
        personalTaskScheduleCheckProvider.overrideWithValue(
          confirmPersonalTask,
        ),
        timeBlockRepositoryProvider.overrideWith(
          blocks == null ? composeDemoBlocks : (_) => blocks(),
        ),
      ],
      child: TarteebApp(
        navigation: navigation,
        initialLocation: '/personal/planner',
        demoAccessEnabled: true,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(TarteebApp)),
    listen: false,
  );
}

Finder field(String label) => find.widgetWithText(TextFormField, label);
Future<void> tap(WidgetTester tester, String label) =>
    tapVisible(tester, find.text(label).last);
Future<void> go(WidgetTester tester, String path) async {
  flow.router(tester).go(path);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('block form scrolls and saves at 3x text on a phone', (
    tester,
  ) async {
    flow.viewport(tester, const Size(320, 700), 3);
    final container = await mount(tester);
    await tester.scrollUntilVisible(
      find.text('Add time block'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tap(tester, 'Add time block');
    final form = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(SingleChildScrollView),
    );
    final scrollable = find
        .descendant(of: form, matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(
      field('Title'),
      250,
      scrollable: scrollable,
    );
    await tester.enterText(field('Title'), 'Read');
    await tester.scrollUntilVisible(
      find.text('Save time block'),
      250,
      scrollable: scrollable,
    );
    await tap(tester, 'Save time block');
    expect(find.byType(Dialog), findsNothing);
    final repo = container.read(timeBlockRepositoryProvider)!;
    expect((await repo.list(TaskMode.personal)).single.title, 'Read');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'create from planner and calendar, navigate across dates and modes',
    (tester) async {
      final container = await mount(tester);
      final repo = container.read(timeBlockRepositoryProvider)!;
      await tap(tester, 'Add time block');
      expect(
        tester.widget<TextFormField>(field('Start date')).controller!.text,
        '2028-02-29',
      );
      await tester.enterText(field('Title'), '  ');
      await tester.enterText(field('End time'), '09:00');
      await tap(tester, 'Save time block');
      expect(find.text('Enter a title.'), findsOneWidget);
      expect(find.text('End must be later than start.'), findsOneWidget);
      expect(await repo.list(TaskMode.personal), isEmpty);
      await tester.enterText(field('Title'), '  Read  ');
      await tester.enterText(field('End time'), '10:00');
      await tap(tester, 'Save time block');
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('2028-02-29 09:00 – 2028-02-29 10:00'), findsOneWidget);
      await go(tester, '/personal');
      expect(find.text('View Tasks'), findsOneWidget);
      await go(tester, '/personal/calendar');
      await tap(tester, 'Day');
      expect(find.text('Read'), findsOneWidget);
      await tap(tester, 'Add time block');
      await tester.enterText(field('Title'), 'Tomorrow');
      await tester.enterText(field('Start date'), '2028-03-01');
      await tester.enterText(field('End date'), '2028-03-01');
      await tap(tester, 'Save time block');
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Read'), findsNothing);
      await go(tester, '/campus/calendar');
      expect(find.text('Study calendar'), findsOneWidget);
      expect(find.text('Add time block'), findsNothing);
      expect(find.text('Read'), findsNothing);
      await go(tester, '/personal/planner');
      await tap(tester, 'Week');
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
      expect(
        await container
            .read(taskRepositoryProvider)
            .fetchTasks(TaskMode.personal),
        isEmpty,
      );
      expect(await repo.list(TaskMode.personal), hasLength(2));
    },
  );

  testWidgets(
    'pending submit disables duplicate taps, retry saves the retained title',
    (tester) async {
      final repo = DelayedBlocks();
      await mount(tester, blocks: () => repo);
      await tap(tester, 'Add time block');
      await tester.enterText(field('Title'), 'Garden');
      await tap(tester, 'Save time block');
      expect(find.text('Saving time block…'), findsOneWidget);
      expect(tester.widget<TextFormField>(field('Title')).enabled, isFalse);
      await tap(tester, 'Save time block');
      expect(repo.attempts, 1);
      repo.gate.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Cannot reach the service'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(field('Title')).controller!.text,
        'Garden',
      );
      await tap(tester, 'Save time block');
      expect((await repo.list(TaskMode.personal)).single.title, 'Garden');
    },
  );

  testWidgets(
    'stale draft cannot write to a replacement account, discard requires confirmation',
    (tester) async {
      final old = DelayedBlocks();
      InMemoryTimeBlockRepository active = old;
      final container = await mount(tester, blocks: () => active);
      await tap(tester, 'Add time block');
      await tester.enterText(field('Title'), 'Private');
      final next = InMemoryTimeBlockRepository('bob');
      active = next;
      container.invalidate(timeBlockRepositoryProvider);
      await tester.pumpAndSettle();
      await tap(tester, 'Save time block');
      expect(find.textContaining('Your account changed'), findsOneWidget);
      expect(old.attempts, 0);
      await tap(tester, 'Cancel');
      await tap(tester, 'Keep editing');
      expect(find.text('Private'), findsOneWidget);
      await tap(tester, 'Cancel');
      await tap(tester, 'Discard changes');
      expect(await next.list(TaskMode.personal), isEmpty);
      expect(find.byType(Dialog), findsNothing);
    },
  );
}
