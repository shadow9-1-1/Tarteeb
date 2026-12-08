import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/focus.dart';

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
  Future<void> start() => model.start(
    TaskMode.campus,
    FocusPhase.focus,
    FocusSettings(sessionMinutes: 1),
  );

  test('start/pause/resume/finish persist; ticks never write or drive elapsed time', () async {
    await model.configure('alice');
    await start();
    now = now.add(const Duration(seconds: 17));
    model.refresh();
    expect(repository.writes, 1);
    await model.pause();
    expect(repository.records['alice']!.remainingMilliseconds, 43000);
    now = now.add(const Duration(hours: 12));
    await model.resume();
    expect(model.state.timer!.remainingAt(now).inSeconds, 43);
    now = now.add(const Duration(seconds: 3));
    await model.finish();
    expect(repository.records['alice']!.status, TimerStatus.finished);
    expect(model.state.timer!.remainingAt(now), Duration.zero);
  });
  test(
    'relaunch restores running, paused and expired timers for only their owner',
    () async {
      await model.configure('alice');
      await start();
      now = now.add(const Duration(seconds: 20));
      final next = FocusTimerViewModel(
        repository,
        clock: () => now,
        saveSession: (_) async {},
      );
      addTearDown(next.dispose);
      await next.configure('bob');
      expect(next.state.timer, isNull);
      await next.configure('alice');
      expect(next.state.timer!.remainingAt(now).inSeconds, 40);
      await next.pause();
      now = now.add(const Duration(days: 1));
      await model.configure('alice', reload: true);
      expect(model.state.timer!.remainingAt(now).inSeconds, 40);
      await model.resume();
      now = now.add(const Duration(hours: 1));
      await next.configure('alice', reload: true);
      expect(next.state.timer!.status, TimerStatus.finished);
    },
  );
  test(
    'duplicate taps and start in another mode cannot reset an active timer',
    () async {
      await model.configure('alice');
      repository.writeGate = Completer<void>();
      final pending = start();
      await Future<void>.delayed(Duration.zero);
      await start();
      expect(repository.writes, 1);
      repository.writeGate!.complete();
      await pending;
      final deadline = model.state.timer!.deadline;
      now = now.add(const Duration(seconds: 5));
      await model.start(
        TaskMode.personal,
        FocusPhase.longBreak,
        FocusSettings.defaults,
      );
      expect(model.state.timer!.deadline, deadline);
      expect(model.state.timer!.mode, TaskMode.campus);
    },
  );
  test('expired timer can restart with a new mode and settings', () async {
    await model.configure('alice');
    await start();
    now = now.add(const Duration(minutes: 2));
    model.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(model.state.timer!.status, TimerStatus.finished);
    await model.start(
      TaskMode.personal,
      FocusPhase.shortBreak,
      FocusSettings(shortBreakMinutes: 7),
    );
    expect(model.state.timer!.mode, TaskMode.personal);
    expect(model.state.timer!.remainingAt(now).inMinutes, 7);
  });
  test('failed saves retain the previous timer and allow retry without false success', () async {
    await model.configure('alice');
    repository.failWrite = true;
    await start();
    expect(model.state.timer, isNull);
    expect(model.state.message, contains('could not be saved'));
    repository.failWrite = false;
    await start();
    now = now.add(const Duration(seconds: 10));
    repository.failWrite = true;
    await model.pause();
    expect(model.state.timer!.status, TimerStatus.running);
    expect(model.state.timer!.remainingAt(now).inSeconds, 50);
    repository.failWrite = false;
    await model.pause();
    expect(model.state.message, isNull);
    expect(model.state.timer!.status, TimerStatus.paused);
  });
  test(
    'late reads and writes cannot restore a signed-out account into memory',
    () async {
      repository.readGate = Completer<void>();
      final reading = model.configure('alice');
      await Future<void>.delayed(Duration.zero);
      await model.configure(null);
      repository.readGate!.complete();
      await reading;
      expect(model.state.owner, isNull);
      await model.configure('alice');
      repository.writeGate = Completer<void>();
      final writing = start();
      await Future<void>.delayed(Duration.zero);
      final switching = model.configure('bob');
      expect(model.state.owner, 'bob');
      expect(model.state.timer, isNull);
      repository.writeGate!.complete();
      await writing;
      await switching;
      expect(model.state.owner, 'bob');
      expect(model.state.timer, isNull);
      expect(repository.records.keys, ['alice']);
    },
  );
  test(
    'restore failure blocks actions and permits retry or owner-scoped reset',
    () async {
      await model.configure('alice');
      await start();
      repository.failRead = true;
      await model.configure('bob');
      expect(model.state.ready, isFalse);
      await start();
      expect(repository.records.keys, ['alice']);
      repository.failWrite = true;
      await model.reset();
      expect(model.state.ready, isFalse);
      repository.failWrite = false;
      await model.reset();
      expect(model.state.ready, isTrue);
      expect(repository.records.keys, ['alice']);
      repository.failRead = false;
      await model.configure('alice', reload: true);
      expect(model.state.timer, isNotNull);
    },
  );
}
