import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/data/preferences_focus_timer_repository.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_lifecycle.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_screen.dart';
import 'package:tarteeb/features/shared/settings/application/settings_providers.dart';
import 'package:tarteeb/features/shared/settings/data/preferences_settings_repository.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S14 native timer persistence, suspension and account isolation',
    (tester) async {
      if (appFlavor != 'development') {
        throw StateError('Use the development flavor.');
      }
      final namespace =
          'focus-integration-${DateTime.now().microsecondsSinceEpoch}';
      var now = DateTime.utc(2026, 12, 3, 12);
      var repository = PreferencesFocusTimerRepository(namespace: namespace);
      final preferences = PreferencesSettingsRepository(namespace: namespace);
      var model = FocusTimerViewModel(
        repository,
        clock: () => now,
        saveSession: (_) async {},
      );
      Future<void> mount(String owner) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              focusTimerViewModelProvider.overrideWithValue(model),
              settingsRepositoryProvider.overrideWithValue(preferences),
            ],
            child: MaterialApp(
              home: FocusLifecycle(
                owner: owner,
                child: const Scaffold(
                  body: CustomScrollView(
                    slivers: [FocusScreen(mode: TaskMode.personal)],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      try {
        await preferences.setFocus(FocusSettings(sessionMinutes: 1));
        await mount('alice');
        await tap('Start focus');
        now = now.add(const Duration(milliseconds: 12500));
        await tap('Pause');
        expect((await repository.read('alice'))!.remainingMilliseconds, 47500);
        await tester.pumpWidget(const SizedBox.shrink());
        model.dispose();
        now = now.add(const Duration(days: 1));
        repository = PreferencesFocusTimerRepository(namespace: namespace);
        expect(
          (await PreferencesSettingsRepository(
            namespace: namespace,
          ).read()).focus.sessionMinutes,
          1,
        );
        model = FocusTimerViewModel(
          repository,
          clock: () => now,
          saveSession: (_) async {},
        );
        await mount('alice');
        expect(find.text('00:48'), findsOneWidget);
        await tap('Resume');
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        now = now.add(const Duration(minutes: 2));
        for (final state in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();
        expect(find.text('Focus finished'), findsOneWidget);
        expect(find.text('00:00'), findsOneWidget);
        await tap('Start focus');
        await tap('Finish');
        expect((await repository.read('alice'))!.status, TimerStatus.finished);
        await tester.pumpWidget(const SizedBox.shrink());
        await mount('bob');
        expect(model.state.timer, isNull);
        expect(await repository.read('bob'), isNull);
        expect((await repository.read('alice'))!.mode, TaskMode.personal);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        model.dispose();
        for (final owner in ['alice', 'bob']) {
          await SharedPreferencesAsync().remove(
            '$namespace.focusTimer.v1.$owner',
          );
        }
        await SharedPreferencesAsync().remove(
          'tarteeb.$namespace.settings.v1.focus',
        );
      }
    },
  );
}
