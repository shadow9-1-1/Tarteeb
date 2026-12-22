import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  final start = DateTime.utc(2026, 12, 3, 12);
  FocusTimer timer([FocusPhase phase = FocusPhase.focus]) => FocusTimer.start(
    owner: 'alice',
    mode: TaskMode.campus,
    phase: phase,
    settings: FocusSettings(
      sessionMinutes: 1,
      shortBreakMinutes: 2,
      longBreakMinutes: 3,
    ),
    now: start,
  );

  test(
    'all phases use configured durations and round-trip with explicit mode',
    () {
      for (final (phase, minutes) in [
        (FocusPhase.focus, 1),
        (FocusPhase.shortBreak, 2),
        (FocusPhase.longBreak, 3),
      ]) {
        final value = FocusTimer.fromJson(timer(phase).toJson());
        expect(value.phase, phase);
        expect(value.mode, TaskMode.campus);
        expect(value.deadline, start.add(Duration(minutes: minutes)));
      }
    },
  );
  test('repeated pause and resume preserve fractional seconds and ignore paused elapsed time', () {
    var value = timer();
    var now = start;
    for (var i = 0; i < 10; i++) {
      now = now.add(const Duration(milliseconds: 125));
      value = value.pause(now);
      expect(value.remainingAt(now).inMilliseconds, 60000 - (i + 1) * 125);
      now = now.add(const Duration(days: 1));
      expect(value.pause(now).remainingAt(now), value.remainingAt(now));
      value = value.resume(now);
      expect(
        value.resume(now.add(const Duration(seconds: 1))).deadline,
        value.deadline,
      );
    }
    expect(value.remainingAt(now).inMilliseconds, 58750);
  });
  test(
    'suspension, boundary and later resume finish once without negative time',
    () {
      for (final elapsed in [
        const Duration(minutes: 1),
        const Duration(days: 10),
      ]) {
        final now = start.add(elapsed);
        final value = timer().at(now);
        expect(value.status, TimerStatus.finished);
        expect(value.remainingAt(now), Duration.zero);
        expect(value.pause(now).resume(now).status, TimerStatus.finished);
        expect(value.finish().toJson(), value.toJson());
      }
    },
  );
  test(
    'early finish from running or paused clears the deadline permanently',
    () {
      for (final value in [
        timer(),
        timer().pause(start.add(const Duration(seconds: 10))),
      ]) {
        final finished = value.finish(start.add(const Duration(seconds: 20)));
        expect(finished.deadline, isNull);
        expect(finished.remainingAt(start), Duration.zero);
        expect(
          FocusTimer.fromJson(finished.toJson()).status,
          TimerStatus.finished,
        );
      }
    },
  );
  test('UTC offsets do not change elapsed time; backward clock is bounded', () {
    final value = timer();
    expect(
      value.remainingAt(DateTime.parse('2026-12-03T14:00:15+02:00')),
      const Duration(seconds: 45),
    );
    expect(
      value.remainingAt(start.subtract(const Duration(hours: 2))),
      const Duration(minutes: 1),
    );
  });
  test('a partial millisecond cannot advance expiry or recorded seconds', () {
    final running = timer();
    final before = running.deadline!.subtract(const Duration(microseconds: 1));
    expect(running.at(before).status, TimerStatus.running);
    expect(running.remainingAt(before), const Duration(milliseconds: 1));
    expect(running.finish(before).focusedMilliseconds, 59999);
    expect(running.at(running.deadline!).focusedMilliseconds, 60000);
    final paused = running.pause(
      start.add(const Duration(microseconds: 999999)),
    );
    expect(paused.finish(before).focusedMilliseconds, 999);
  });
  test('invalid persisted state and invalid duration inputs are rejected', () {
    for (final change in <Map<String, dynamic>>[
      {'owner': ''},
      {'mode': 'other'},
      {'remainingMs': -1},
      {'durationMs': 0},
      {'remainingMs': 60001},
      {'deadline': null},
      {'status': 'paused'},
      {'status': 'finished'},
      {'phase': 'unknown'},
      {'deadline': '2026-12-03T12:01:00'},
    ]) {
      expect(
        () => FocusTimer.fromJson({...timer().toJson(), ...change}),
        throwsA(anything),
      );
    }
    for (final minutes in [0, -1, 181]) {
      expect(() => FocusSettings(sessionMinutes: minutes), throwsRangeError);
    }
    expect(() => FocusSettings(shortBreakMinutes: 61), throwsRangeError);
    expect(() => FocusSettings(longBreakMinutes: 0), throwsRangeError);
  });
}
