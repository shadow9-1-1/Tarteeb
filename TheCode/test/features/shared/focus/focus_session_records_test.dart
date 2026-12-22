import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/focus/application/focus_session_records.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/data/preferences_focus_session_repository.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/focus.dart';
import '../../../support/personal_focus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;
  late MemoryFocusTimers timers;
  late MemoryFocusHistory history;
  late FocusSessionRecorder recorder;
  late FocusTimerViewModel model;
  setUp(() async {
    now = DateTime.utc(2026, 12, 8, 10);
    timers = MemoryFocusTimers();
    history = MemoryFocusHistory();
    recorder = FocusSessionRecorder(history, (_) {});
    model = FocusTimerViewModel(
      timers,
      clock: () => now,
      saveSession: recorder.save,
    );
    await model.configure('alice');
  });
  tearDown(() => model.dispose());
  Future<void> start(TaskMode mode) =>
      model.start(mode, FocusPhase.focus, FocusSettings(sessionMinutes: 1));

  for (final mode in TaskMode.values) {
    test(
      '${mode.name} unlinked finish records actual active seconds and stable timestamps once',
      () async {
        final started = now;
        await start(mode);
        final id = model.state.timer!.sessionId;
        expect(id, isNotNull);
        now = now.add(const Duration(milliseconds: 10500));
        await model.pause();
        now = now.add(const Duration(minutes: 5));
        await model.resume();
        now = now.add(const Duration(milliseconds: 5500));
        final ending = model.finish();
        await model.finish();
        await ending;
        await model.finish();
        await model.retrySession();
        final saved = history.records.values.single;
        expect(saved.metadata.id, id);
        expect(saved.metadata.ownerId, 'alice');
        expect(saved.mode, mode);
        expect(saved.startedAt, started);
        expect(saved.endedAt, now);
        expect(saved.durationSeconds, 16);
        expect(saved.taskId, isNull);
        expect(history.writes, 1);
        expect(model.state.timer!.recorded, isTrue);
      },
    );
  }

  test(
    'elapsed time survives wall clock jumps and excludes paused time',
    () async {
      var elapsed = const Duration(hours: 3);
      final timer = FocusTimerViewModel(
        timers,
        clock: () => now,
        elapsed: () => elapsed,
        saveSession: recorder.save,
      );
      addTearDown(timer.dispose);
      await timer.configure('alice');
      final start = now;
      await timer.start(
        TaskMode.personal,
        FocusPhase.focus,
        FocusSettings(sessionMinutes: 1),
      );
      elapsed += const Duration(milliseconds: 12500);
      now = now.add(const Duration(days: 1));
      timer.refresh();
      expect(timer.state.timer!.remainingAt(timer.now).inMilliseconds, 47500);
      now = start.subtract(const Duration(hours: 2));
      elapsed += const Duration(seconds: 2);
      await timer.pause();
      expect(timer.state.timer!.remainingMilliseconds, 45500);
      elapsed += const Duration(minutes: 4);
      await timer.resume();
      elapsed += const Duration(milliseconds: 1500);
      await timer.finish();
      final saved = history.records.values.single;
      expect(saved.startedAt, start);
      expect(saved.endedAt, start.add(const Duration(minutes: 4, seconds: 16)));
      expect(saved.durationSeconds, 16);
      expect(timer.state.timer!.remainingAt(timer.now), Duration.zero);
      await timer.start(
        TaskMode.personal,
        FocusPhase.focus,
        FocusSettings.defaults,
      );
      expect(timer.state.timer!.startedAt, now);
    },
  );

  test(
    'repeated resume, finish and retry during expiry commit only once',
    () async {
      now = DateTime.utc(2026, 11, 1, 5, 59, 30);
      await start(TaskMode.campus);
      final running = model.state.timer!;
      history.gate = Completer<void>();
      now = now.add(const Duration(hours: 3));
      final saved = model.changes.firstWhere(
        (state) => state.timer?.recorded == true,
      );
      model.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(history.writes, 1);
      model.refresh();
      await model.resume();
      await model.finish();
      await model.retrySession();
      history.gate!.complete();
      await saved;
      await model.finish();
      await model.retrySession();
      await model.configure('alice', reload: true);
      expect(history.writes, 1);
      expect(timers.writes, 3);
      final entry = history.records.values.single;
      expect(entry.metadata.id, running.sessionId);
      expect(entry.endedAt, DateTime.utc(2026, 11, 1, 6, 0, 30));
      expect(entry.durationSeconds, 60);
      expect(model.state.timer!.remainingAt(now), Duration.zero);
    },
  );

  test(
    'a failed receipt waits for explicit retry despite stale controls',
    () async {
      await start(TaskMode.personal);
      now = now.add(const Duration(seconds: 15));
      history.failWrite = true;
      await model.finish();
      history.failWrite = false;
      await model.finish();
      await model.resume();
      await start(TaskMode.campus);
      expect(history.writes, 1);
      expect(model.state.timer!.pendingRecord, isTrue);
      await model.retrySession();
      expect(history.records.values.single.durationSeconds, 15);
    },
  );

  test(
    'expiry during a slow initial write saves the original deadline',
    () async {
      timers.writeGate = Completer<void>();
      final starting = start(TaskMode.campus);
      await Future<void>.delayed(Duration.zero);
      final deadline = now.add(const Duration(minutes: 1));
      now = deadline.add(const Duration(seconds: 1));
      model.refresh();
      timers.writeGate!.complete();
      await starting;
      expect(model.state.timer!.recorded, isTrue);
      expect(history.records.values.single.endedAt, deadline);
      expect(history.writes, 1);
    },
  );

  test(
    'restoring after a clock rollback preserves saved active time',
    () async {
      await start(TaskMode.personal);
      now = now.add(const Duration(seconds: 12));
      await model.pause();
      now = now.subtract(const Duration(days: 1));
      var elapsed = Duration.zero;
      final restored = FocusTimerViewModel(
        timers,
        clock: () => now,
        elapsed: () => elapsed,
        saveSession: recorder.save,
      );
      addTearDown(restored.dispose);
      await restored.configure('alice');
      await restored.resume();
      elapsed += const Duration(seconds: 3);
      await restored.finish();
      final record = history.records.values.single;
      expect(record.durationSeconds, 15);
      expect(record.endedAt.difference(record.startedAt).inSeconds, 15);
    },
  );

  test('process recreation restores running/paused receipts and expires at the deadline', () async {
    await start(TaskMode.campus);
    final id = model.state.timer!.sessionId;
    now = now.add(const Duration(seconds: 10));
    await model.pause();
    final paused = FocusTimer.fromJson(
      jsonDecode(jsonEncode(timers.records['alice']!.toJson()))
          as Map<String, dynamic>,
    );
    timers.records['alice'] = paused;
    now = now.add(const Duration(hours: 1));
    final next = FocusTimerViewModel(
      timers,
      clock: () => now,
      saveSession: recorder.save,
    );
    addTearDown(next.dispose);
    await next.configure('alice');
    expect(next.state.timer!.remainingAt(now).inSeconds, 50);
    expect(history.records, isEmpty);
    await next.resume();
    final deadline = next.state.timer!.deadline;
    now = now.add(const Duration(days: 2));
    await next.configure('alice', reload: true);
    expect(history.records[id]!.endedAt, deadline);
    expect(history.records[id]!.durationSeconds, 60);
    await next.configure('alice', reload: true);
    expect(history.writes, 1);
  });

  test('failed durable receipt keeps original finish in memory, blocks reset and retries exactly', () async {
    await start(TaskMode.campus);
    now = now.add(const Duration(seconds: 7));
    final ended = now;
    timers.failWrite = true;
    await model.finish();
    expect(model.state.timer!.pendingRecord, isTrue);
    expect(history.records, isEmpty);
    await model.reset();
    expect(model.state.timer!.endedAt, ended);
    now = now.add(const Duration(hours: 1));
    timers.failWrite = false;
    await model.retrySession();
    expect(history.records.values.single.endedAt, ended);
    expect(history.records.values.single.durationSeconds, 7);
  });

  test('lost local acknowledgement and uncertain remote acknowledgement reconcile identical receipt', () async {
    await start(TaskMode.personal);
    now = now.add(const Duration(seconds: 8));
    final pending = model.state.timer!.finish(now);
    // Simulate server commit followed by process death before local confirmation.
    await recorder.save(pending);
    timers.records['alice'] = FocusTimer.fromJson(pending.toJson());
    await model.configure('alice', reload: true);
    expect(model.state.timer!.recorded, isTrue);
    expect(history.records, hasLength(1));
    history.loseAcknowledgement = true;
    await start(TaskMode.personal);
    now = now.add(const Duration(seconds: 4));
    await model.finish();
    expect(model.state.timer!.recorded, isTrue);
    expect(history.records, hasLength(2));
  });

  test('network failure survives recreation; account change ignores late completion', () async {
    await start(TaskMode.campus);
    now = now.add(const Duration(seconds: 9));
    history.failWrite = true;
    await model.finish();
    final receipt = model.state.timer!;
    final next = FocusTimerViewModel(
      timers,
      clock: () => now,
      saveSession: recorder.save,
    );
    addTearDown(next.dispose);
    await next.configure('alice');
    expect(next.state.timer!.sessionId, receipt.sessionId);
    expect(next.state.timer!.pendingRecord, isTrue);
    history.failWrite = false;
    history.gate = Completer<void>();
    final saving = next.retrySession();
    await Future<void>.delayed(Duration.zero);
    final switching = next.configure('bob');
    history.gate!.complete();
    await saving;
    await switching;
    expect(next.state.owner, 'bob');
    expect(next.state.timer, isNull);
    await next.configure('alice');
    expect(next.state.timer!.recorded, isTrue);
    expect(history.records, hasLength(1));
  });

  test(
    'foreign owner or different record at receipt ID cannot acknowledge a save',
    () async {
      await start(TaskMode.campus);
      now = now.add(const Duration(seconds: 10));
      final receipt = model.state.timer!.finish(now);
      await expectLater(
        FocusSessionRecorder(MemoryFocusHistory('bob'), (_) {}).save(receipt),
        throwsA(isA<RepositoryFailure>()),
      );
      history.records[receipt.sessionId!] = FocusDocument(
        metadata: DocumentMetadata(id: receipt.sessionId!, ownerId: 'alice'),
        mode: TaskMode.campus,
        startedAt: receipt.startedAt!,
        endedAt: receipt.endedAt!,
        durationSeconds: 5,
      );
      await expectLater(
        recorder.save(receipt),
        throwsA(isA<RepositoryFailure>()),
      );
      expect(history.records.values.single.durationSeconds, 5);
    },
  );

  test('legacy unlinked timers, breaks and subsecond finishes do not fabricate history', () async {
    await start(TaskMode.campus);
    final oldJson = model.state.timer!.toJson()..remove('session');
    timers.records['alice'] = FocusTimer.fromJson(oldJson);
    now = now.add(const Duration(minutes: 2));
    await model.configure('alice', reload: true);
    expect(model.state.timer!.sessionId, isNull);
    expect(history.records, isEmpty);
    await start(TaskMode.campus);
    now = now.add(const Duration(milliseconds: 900));
    await model.finish();
    expect(model.state.timer!.recorded, isTrue);
    await model.start(
      TaskMode.personal,
      FocusPhase.shortBreak,
      FocusSettings.defaults,
    );
    now = now.add(const Duration(minutes: 10));
    model.refresh();
    expect(history.records, isEmpty);
  });

  test('invalid serialized receipts fail closed', () async {
    await start(TaskMode.campus);
    final json = model.state.timer!.toJson();
    final receipt = json['session'] as Map<String, Object?>;
    for (final patch in [
      <String, Object?>{'id': '../bad'},
      {'startedAt': 'invalid'},
      {'recorded': true},
      {'focusedMs': 1000},
    ]) {
      expect(
        () => FocusTimer.fromJson({
          ...json,
          'session': {...receipt, ...patch},
        }),
        throwsA(anything),
      );
    }
  });

  test('native demo repository isolates modes/owners and serializes competing receipt creates', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final first = PreferencesFocusSessionRepository(
      ownerId: 'alice',
      namespace: 'session-test',
    );
    final second = PreferencesFocusSessionRepository(
      ownerId: 'alice',
      namespace: 'session-test',
    );
    await start(TaskMode.campus);
    now = now.add(const Duration(seconds: 5));
    final receipt = model.state.timer!.finish(now);
    await Future.wait([
      FocusSessionRecorder(first, (_) {}).save(receipt),
      FocusSessionRecorder(second, (_) {}).save(receipt),
    ]);
    expect((await second.list(TaskMode.campus)).single.durationSeconds, 5);
    expect(await first.list(TaskMode.personal), isEmpty);
    expect(await first.fetch(receipt.sessionId!, TaskMode.personal), isNull);
    expect(
      await PreferencesFocusSessionRepository(
        ownerId: 'bob',
        namespace: 'session-test',
      ).list(TaskMode.campus),
      isEmpty,
    );
  });
}
