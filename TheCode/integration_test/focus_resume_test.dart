import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tarteeb/features/shared/focus/application/focus_session_records.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/data/preferences_focus_session_repository.dart';
import 'package:tarteeb/features/shared/focus/data/preferences_focus_timer_repository.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_lifecycle.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_screen.dart';
import 'package:tarteeb/features/shared/settings/application/settings_providers.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

// tool/verify_focus_resume.ps1 sends Home and reopens the activity on each cue.
Future<void> background(String cue) async {
  final resumed = Completer<void>();
  var paused = false;
  final listener = AppLifecycleListener(
    onPause: () => paused = true,
    onResume: () {
      if (paused && !resumed.isCompleted) resumed.complete();
    },
  );
  try {
    debugPrint('FOCUS_HOME_$cue');
    await resumed.future.timeout(const Duration(seconds: 100));
  } finally {
    listener.dispose();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android Home and resume count background time and save expiry once',
    (tester) async {
      expect(appFlavor, 'development');
      const owner = 'resume-test';
      const mode = TaskMode.campus;
      final namespace = 'resume-${DateTime.now().microsecondsSinceEpoch}';
      final timers = PreferencesFocusTimerRepository(namespace: namespace);
      final history = PreferencesFocusSessionRepository(
        ownerId: owner,
        namespace: namespace,
      );
      final settings = FocusSettings(sessionMinutes: 1);
      var saves = 0;
      late ProviderContainer container;
      final model = FocusTimerViewModel(
        timers,
        saveSession: (timer) {
          saves++;
          return container.read(focusSessionRecorderProvider).save(timer);
        },
      );
      container = ProviderContainer(
        overrides: [
          focusTimerViewModelProvider.overrideWithValue(model),
          focusSessionRepositoryProvider.overrideWithValue(history),
          focusSettingsProvider.overrideWith((ref) async => settings),
        ],
      );
      try {
        await model.configure(owner);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: FocusLifecycle(
                owner: owner,
                child: Scaffold(
                  body: CustomScrollView(slivers: [FocusScreen(mode: mode)]),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await model.start(mode, FocusPhase.focus, settings);
        await tester.pumpAndSettle();
        final running = model.state.timer!;
        await background('SHORT');
        await tester.pumpAndSettle();
        expect(model.state.timer!.status, TimerStatus.running);
        expect(
          running.remainingAt(model.now).inMilliseconds,
          inInclusiveRange(1, 58000),
        );
        expect(find.text('01:00'), findsNothing);
        expect(await history.list(mode), isEmpty);

        await background('EXPIRY');
        // Resume should already have triggered recording before the next tick.
        expect(model.state.busy || model.state.timer!.recorded, isTrue);
        await tester.pumpAndSettle();
        expect(find.text('00:00'), findsOneWidget);
        expect(find.text('Focus finished'), findsOneWidget);
        expect(find.text('1m 0s focused'), findsOneWidget);
        model.refresh();
        await model.finish();
        await model.configure(owner, reload: true);
        expect(model.state.timer!.recorded, isTrue);
        expect(saves, 1);
        final entry = (await history.list(mode)).single;
        expect(entry.metadata.id, running.sessionId);
        expect(entry.startedAt, running.startedAt);
        expect(entry.endedAt, running.deadline);
        expect(entry.durationSeconds, 60);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        model.dispose();
        container.dispose();
        await timers.clear(owner);
        await SharedPreferencesAsync().remove(
          '$namespace.personalFocus.v1.$owner',
        );
      }
    },
    skip: !const bool.fromEnvironment('FOCUS_ADB_TEST'),
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
