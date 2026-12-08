import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_lifecycle.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_screen.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_duration_form.dart';
import 'package:tarteeb/features/shared/settings/application/settings_providers.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/focus.dart';
import '../../../support/navigation.dart';

void main() {
  late DateTime now;
  late MemoryFocusTimers repository;
  late FocusTimerViewModel model;
  setUp(() {
    now = DateTime.utc(2026, 12, 3, 12);
    repository = MemoryFocusTimers();
    model = FocusTimerViewModel(
      repository,
      clock: () => now,
      saveSession: (_) async {},
    );
    addTearDown(model.dispose);
  });
  Future<void> mount(WidgetTester tester) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        focusTimerViewModelProvider.overrideWithValue(model),
        focusSettingsProvider.overrideWith(
          (ref) async => FocusSettings(sessionMinutes: 1),
        ),
      ],
      child: const MaterialApp(
        home: FocusLifecycle(
          owner: 'alice',
          child: Scaffold(
            body: CustomScrollView(
              slivers: [FocusScreen(mode: TaskMode.campus)],
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('controls persist exact pause/resume/finish and select a break', (
    tester,
  ) async {
    await mount(tester);
    await tester.pumpAndSettle();
    expect(find.text('01:00'), findsOneWidget);
    await tapVisible(tester, find.text('Start focus'));
    now = now.add(const Duration(milliseconds: 10500));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('00:50'), findsOneWidget);
    await tapVisible(tester, find.text('Pause'));
    now = now.add(const Duration(hours: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('00:50'), findsOneWidget);
    await tapVisible(tester, find.text('Resume'));
    expect(repository.records['alice']!.remainingMilliseconds, 49500);
    await tapVisible(tester, find.text('Finish'));
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('Focus finished'), findsOneWidget);
    await tapVisible(tester, find.byType(DropdownButtonFormField<FocusPhase>));
    await tapVisible(tester, find.text('Short break').last);
    await tapVisible(tester, find.text('Start short break'));
    expect(repository.records['alice']!.phase, FocusPhase.shortBreak);
    expect(find.text('05:00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('app resume expires timer without background ticks', (
    tester,
  ) async {
    await mount(tester);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Start focus'));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    now = now.add(const Duration(minutes: 5));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('Focus finished'), findsOneWidget);
    expect(repository.writes, 3);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('save failure is visible and retry leaves controls usable', (
    tester,
  ) async {
    await mount(tester);
    await tester.pumpAndSettle();
    repository.failWrite = true;
    await tapVisible(tester, find.text('Start focus'));
    expect(find.textContaining('could not be saved'), findsOneWidget);
    expect(find.text('Pause'), findsNothing);
    repository.failWrite = false;
    await tapVisible(tester, find.text('Start focus'));
    expect(find.text('Pause'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('restore failure exposes retry and reset recovery', (
    tester,
  ) async {
    repository.failRead = true;
    await mount(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be restored'), findsOneWidget);
    await tapVisible(tester, find.text('Reset saved timer'));
    await tapVisible(tester, find.text('Start focus'));
    expect(model.state.timer!.status, TimerStatus.running);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'duration form gives accessible inline validation and preserves other preferences',
    (tester) async {
      final semantics = tester.ensureSemantics();
      FocusSettings? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FocusDurationForm(
                settings: FocusSettings(
                  autoStartBreaks: true,
                  sessionsBeforeLongBreak: 6,
                ),
                onSave: (value) async {
                  saved = value;
                },
              ),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextFormField).at(0), '');
      await tester.enterText(find.byType(TextFormField).at(1), '0');
      await tester.enterText(find.byType(TextFormField).at(2), '1.5');
      await tapVisible(tester, find.text('Save durations'));
      expect(saved, isNull);
      expect(
        find.bySemanticsLabel(
          'Focus minutes: Enter a whole number from 1 to 180.',
        ),
        findsOneWidget,
      );
      expect(find.text('Enter a whole number from 1 to 60.'), findsNWidgets(2));
      for (final (i, value) in [(0, '30'), (1, '8'), (2, '20')]) {
        await tester.enterText(find.byType(TextFormField).at(i), value);
      }
      await tapVisible(tester, find.text('Save durations'));
      expect(saved!.sessionMinutes, 30);
      expect(saved!.shortBreakMinutes, 8);
      expect(saved!.longBreakMinutes, 20);
      expect(saved!.autoStartBreaks, isTrue);
      expect(saved!.sessionsBeforeLongBreak, 6);
      expect(find.text('Durations saved for your next timer.'), findsOneWidget);
      semantics.dispose();
    },
  );
  testWidgets(
    'small viewport and large text keep timer and settings scrollable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(tester);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Configure durations'));
      await tester.ensureVisible(find.text('Save durations'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
