import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:tarteeb/features/shared/focus/data/preferences_focus_timer_repository.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  final now = DateTime.utc(2026, 12, 3);
  FocusTimer timer(String owner) => FocusTimer.start(
    owner: owner,
    mode: TaskMode.personal,
    phase: FocusPhase.shortBreak,
    settings: FocusSettings.defaults,
    now: now,
  );
  test('device persistence survives recreation and isolates owners and environments', () async {
    final first = PreferencesFocusTimerRepository(namespace: 'development');
    await first.save(timer('alice'));
    await first.save(timer('bob').pause(now.add(const Duration(seconds: 10))));
    final next = PreferencesFocusTimerRepository(namespace: 'development');
    expect((await next.read('alice'))!.toJson(), timer('alice').toJson());
    expect((await next.read('bob'))!.status, TimerStatus.paused);
    expect(await next.read('carol'), isNull);
    expect(
      await PreferencesFocusTimerRepository(namespace: 'production')
          .read('alice'),
      isNull,
    );
    await next.clear('bob');
    expect(await next.read('bob'), isNull);
    expect(await next.read('alice'), isNotNull);
  });
  test(
    'corruption and mismatched owner are explicit errors with reset recovery',
    () async {
      final repository = PreferencesFocusTimerRepository(namespace: 'test');
      final preferences = SharedPreferencesAsync();
      for (final raw in ['invalid', jsonEncode(timer('bob').toJson())]) {
        await preferences.setString('test.focusTimer.v1.alice', raw);
        await expectLater(repository.read('alice'), throwsA(anything));
        await repository.clear('alice');
        expect(await repository.read('alice'), isNull);
      }
    },
  );
}
