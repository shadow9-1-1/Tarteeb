import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/personal/application/routine_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' show router, viewport;
import '../../support/navigation.dart';

class ControlledRoutines extends InMemoryRoutineRepository {
  ControlledRoutines() : super('alice');
  bool fail = false;
  @override
  Future<List<RoutineDocument>> list(TaskMode mode) async {
    if (fail) throw const RepositoryFailure(FailureKind.network);
    return super.list(mode);
  }

  bool failWrite = false;
  int saves = 0;
  Completer<void>? gate;

  @override
  Future<WriteAcknowledgement> create(RoutineDocument document) async {
    saves++;
    await gate?.future;
    if (failWrite) throw const RepositoryFailure(FailureKind.network);
    return super.create(document);
  }
}

void main() {
  late DateTime now;
  late ControlledRoutines routines;
  setUp(() {
    now = DateTime.utc(2028, 2, 29, 23, 59);
    routines = ControlledRoutines();
  });
  Future<void> mount(
    WidgetTester t, {
    String path = '/personal/routines',
  }) async {
    final navigation = testNavigation(
      auth: TestAuthSession(authenticated: true),
    );
    await navigation.initialize();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          appClockProvider.overrideWithValue(() => now),
          taskRepositoryProvider.overrideWithValue(
            InMemoryTaskRepository(const []),
          ),
          routineRepositoryProvider.overrideWithValue(routines),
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

  Future<void> tap(WidgetTester t, String label) =>
      tapVisible(t, find.text(label).last);

  Future<void> fill(WidgetTester t, String title, String first) async {
    await t.enterText(find.byType(TextFormField).first, title);
    await t.enterText(find.byType(TextFormField).last, first);
  }

  testWidgets(
    'FR-P11 create, complete, restart, edit and reuse across navigation',
    (t) async {
      viewport(t, const Size(600, 1500));
      await mount(t, path: '/personal');
      await tap(t, 'Routines');
      expect(find.textContaining('No routines yet'), findsOneWidget);
      await tap(t, 'Add routine');
      await tap(t, 'Save routine');
      expect(find.text('Enter a routine title.'), findsOneWidget);
      expect(find.text('Enter a step title.'), findsOneWidget);
      await fill(t, '  Coffee break  ', 'Grind beans');
      await tap(t, 'Custom');
      await tap(t, 'Add step');
      await t.enterText(find.byType(TextFormField).last, 'Brew');
      await tap(t, 'Save routine');
      expect(find.text('Coffee break'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);
      await tap(t, 'Grind beans');
      await tap(t, 'Personal dashboard');
      expect(find.text('Next step · Brew'), findsOneWidget);
      await tap(t, 'Today’s routines');
      expect(find.text('1 of 2 steps complete'), findsOneWidget);
      await tap(t, 'Brew');
      expect(find.text('2 of 2 steps complete'), findsOneWidget);
      await tap(t, 'Start again');
      await tap(t, 'Cancel');
      expect(find.text('2 of 2 steps complete'), findsOneWidget);
      await tap(t, 'Start again');
      await tap(t, 'Start again');
      expect(find.text('0 of 2 steps complete'), findsOneWidget);
      await tap(t, 'Grind beans');
      await tap(t, 'Edit routine');
      await t.enterText(find.byType(TextFormField).first, 'Morning coffee');
      await tap(t, 'Morning');
      await tap(t, 'Remove step 2');
      await tap(t, 'Save routine');
      expect(find.text('1 of 1 step complete'), findsOneWidget);
      expect(
        (await routines.list(TaskMode.personal)).single.type,
        RoutineType.morning,
      );
      now = DateTime.utc(2028, 3);
      await t.pump(const Duration(minutes: 1));
      await t.pumpAndSettle();
      expect(find.text('0 of 1 step complete'), findsOneWidget);
      await tap(t, 'Grind beans');
      expect(
        (await routines.list(TaskMode.personal)).single.progressDate,
        '2028-03-01',
      );
      router(t).go('/campus/tasks');
      await t.pumpAndSettle();
      expect(find.text('Routines'), findsNothing);
      expect(find.text('Morning coffee'), findsNothing);
    },
  );

  testWidgets(
    'failed loads and saves can retry without losing a draft or duplicating a routine',
    (t) async {
      viewport(t, const Size(600, 1300));
      routines.fail = true;
      await mount(t);
      routines.fail = false;
      await tap(t, 'Retry routines');
      await tap(t, 'Add routine');
      await fill(t, 'Sleep', 'Read');
      await tap(t, 'Evening');
      routines.gate = Completer<void>();
      routines.failWrite = true;
      await tap(t, 'Save routine');
      await tap(t, 'Saving…');
      expect(routines.saves, 1);
      routines.gate!.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('Reconnect and try again'), findsOneWidget);
      routines.failWrite = false;
      await tap(t, 'Save routine');
      expect(find.text('Read'), findsOneWidget);
      final saved = (await routines.list(TaskMode.personal)).single;
      expect(saved.title, 'Sleep');
      expect(saved.type, RoutineType.evening);
    },
  );

  testWidgets('narrow form supports large text and confirmed discard', (
    t,
  ) async {
    viewport(t, const Size(320, 700), 2);
    await mount(t);
    await t.scrollUntilVisible(
      find.text('Add routine'),
      260,
      scrollable: find.byType(Scrollable).last,
    );
    await tap(t, 'Add routine');
    await fill(t, 'Wake up', 'Water');
    await tap(t, 'Cancel');
    await tap(t, 'Discard changes');
    expect(await routines.list(TaskMode.personal), isEmpty);
    expect(t.takeException(), isNull);
  });
}
