import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/focus/application/focus_session_records.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_screen.dart';
import 'package:tarteeb/features/shared/settings/application/settings_providers.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/focus.dart';
import '../../../support/personal_focus.dart';
import '../../../support/navigation.dart';

void main() {
  for (final mode in TaskMode.values) {
    testWidgets(
      '${mode.name} finished receipt retries and displays both timestamps in its history only',
      (tester) async {
        var now = DateTime.utc(2026, 12, 8, 10);
        final history = MemoryFocusHistory();
        late ProviderContainer container;
        final model = FocusTimerViewModel(
          MemoryFocusTimers(),
          clock: () => now,
          saveSession: (timer) =>
              container.read(focusSessionRecorderProvider).save(timer),
        );
        container = ProviderContainer(
          overrides: [
            focusSessionRepositoryProvider.overrideWithValue(history),
            focusTimerViewModelProvider.overrideWithValue(model),
            focusSettingsProvider.overrideWith(
              (ref) async => FocusSettings(sessionMinutes: 1),
            ),
          ],
        );
        addTearDown(model.dispose);
        addTearDown(container.dispose);
        await model.configure('alice');
        Future<void> mount(TaskMode current) async {
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                home: Scaffold(
                  body: CustomScrollView(slivers: [FocusScreen(mode: current)]),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await mount(mode);
        await tapVisible(tester, find.text('Start focus'));
        now = now.add(const Duration(seconds: 12));
        history.failWrite = true;
        await tapVisible(tester, find.text('Finish'));
        expect(find.text('Retry saving session'), findsOneWidget);
        expect(find.text('Start focus'), findsNothing);
        expect(find.text('0m 12s focused'), findsNothing);
        history.failWrite = false;
        await tapVisible(tester, find.text('Retry saving session'));
        expect(find.text('Focus session saved.'), findsOneWidget);
        await tester.ensureVisible(find.text('0m 12s focused'));
        await tester.pumpAndSettle();
        expect(find.text('Started 2026-12-08 10:00:00 · UTC'), findsOneWidget);
        expect(find.text('Ended 2026-12-08 10:00:12 · UTC'), findsOneWidget);
        expect(history.records, hasLength(1));
        final other = mode == TaskMode.campus
            ? TaskMode.personal
            : TaskMode.campus;
        await mount(other);
        expect(find.text('0m 12s focused'), findsNothing);
        expect(find.text('No saved focus sessions yet.'), findsOneWidget);
        history.failRead = true;
        await tapVisible(tester, find.text('Refresh focus history'));
        expect(find.text('Retry focus history'), findsOneWidget);
        history.failRead = false;
        await tapVisible(tester, find.text('Retry focus history'));
        expect(find.text('No saved focus sessions yet.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
