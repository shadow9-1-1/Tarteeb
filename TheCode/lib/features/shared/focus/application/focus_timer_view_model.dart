import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/domain/app_settings.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/focus_timer.dart';

final focusTimerViewModelProvider = Provider<FocusTimerViewModel?>(
  (ref) => null,
);

class FocusTimerState {
  const FocusTimerState({
    this.owner,
    this.timer,
    this.busy = false,
    this.ready = false,
    this.message,
  });
  final String? owner;
  final FocusTimer? timer;
  final bool busy, ready;
  final String? message;
}

class FocusTimerViewModel {
  FocusTimerViewModel(
    this._repository, {
    DateTime Function()? clock,
    Duration Function()? elapsed,
    this.linkTask,
    this.linkStudy,
    this.saveSession,
  }) : _clock = clock ?? DateTime.now,
       _elapsed = elapsed ?? (clock == null ? _stopwatch() : null);
  final FocusTimerRepository _repository;
  final Future<FocusTaskLink> Function(String owner, String taskId)? linkTask;
  final Future<FocusStudyLink?> Function(String owner, String id)? linkStudy;
  final Future<void> Function(FocusTimer timer)? saveSession;
  final DateTime Function() _clock;
  final Duration Function()? _elapsed;
  static Duration Function() _stopwatch() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  DateTime Function()? _sample;
  DateTime get now => _sample?.call() ?? _clock().toUtc();

  // Sample UTC once per start/restore. The stopwatch keeps running while
  // backgrounded. A controlled clock can drive both time sources in tests.
  DateTime _anchor([FocusTimer? timer]) {
    final wall = _clock().toUtc();
    final earliest = timer?.earliestRestoreTime;
    final start = earliest != null && wall.isBefore(earliest) ? earliest : wall;
    final baseline = _elapsed?.call();
    var latest = start;
    _sample = () {
      final sample = baseline == null
          ? start.add(_clock().toUtc().difference(wall))
          : start.add(_elapsed!() - baseline);
      if (sample.isAfter(latest)) latest = sample;
      return latest;
    };
    return start;
  }

  final _changes = StreamController<FocusTimerState>.broadcast(sync: true);
  Stream<FocusTimerState> get changes => _changes.stream;
  FocusTimerState _state = const FocusTimerState();
  FocusTimerState get state => _state;
  int _generation = 0;
  bool _disposed = false;
  Future<void>? _tail;

  void _emit(FocusTimerState state) {
    if (_disposed) return;
    _state = state;
    _changes.add(state);
  }

  Future<void> _serial(Future<void> Function() work) {
    final result = (_tail ?? Future<void>.value()).then((_) => work());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> configure(String? owner, {bool reload = false}) {
    if (_disposed || (!reload && state.owner == owner)) return Future.value();
    final generation = ++_generation;
    _sample = null;
    _emit(FocusTimerState(owner: owner, busy: owner != null));
    if (owner == null) return Future.value();
    return _serial(() async {
      if (!_current(generation)) return;
      try {
        final timer = await _repository.read(owner);
        if (timer != null && timer.owner != owner) {
          throw StateError('Wrong owner');
        }
        if (_current(generation)) {
          final restored = timer?.at(_anchor(timer));
          if (restored?.pendingRecord == true) {
            await _record(restored!, generation);
          } else {
            _emit(FocusTimerState(owner: owner, ready: true, timer: restored));
          }
        }
      } catch (_) {
        if (_current(generation)) {
          _emit(
            FocusTimerState(
              owner: owner,
              message: 'Your timer could not be restored. Retry or reset this device’s timer.',
            ),
          );
        }
      }
    });
  }

  bool _current(int generation) => !_disposed && generation == _generation;

  /// UI ticks and app resume only sample the deadline; they never subtract ticks.
  void refresh() {
    if (!state.ready ||
        state.busy ||
        state.timer?.status != TimerStatus.running) {
      return;
    }
    final sampled = state.timer?.at(now);
    if (sampled?.pendingRecord == true) {
      unawaited(_change(() => sampled));
      return;
    }
    _emit(
      FocusTimerState(
        owner: state.owner,
        ready: true,
        timer: sampled,
        message: state.message,
      ),
    );
  }

  Future<void> start(
    TaskMode mode,
    FocusPhase phase,
    FocusSettings settings, {
    String? taskId,
    FocusStudyLink? study,
  }) => _change(() async {
    final current = state.timer?.at(now);
    if (current != null &&
        (current.status != TimerStatus.finished || current.pendingRecord)) {
      return current;
    }
    final owner = state.owner!;
    FocusStudyLink? verified;
    if (study != null) {
      if (mode != TaskMode.campus ||
          phase != FocusPhase.focus ||
          taskId != null) {
        throw StateError('Invalid study timer.');
      }
      verified = await linkStudy?.call(owner, study.id);
      if (verified == null ||
          verified.id != study.id ||
          verified.courseId != study.courseId ||
          verified.minutes != study.minutes) {
        throw StateError('Study session changed.');
      }
    }
    FocusTaskLink? link;
    if (taskId != null) {
      if (mode != TaskMode.personal ||
          phase != FocusPhase.focus ||
          linkTask == null) {
        throw StateError('Task focus is unavailable.');
      }
      link = await linkTask!(owner, taskId);
    }
    return FocusTimer.start(
      owner: owner,
      mode: mode,
      phase: phase,
      settings: settings,
      now: _anchor(),
      taskLink: link,
      studyLink: verified,
    );
  });
  Future<void> pause() => _change(() => state.timer?.pause(now));
  Future<void> resume() => _change(() => state.timer?.resume(now));
  Future<void> finish() {
    // A completion listener can issue Finish while the saved state is still
    // being delivered. Do not publish another busy state or rewrite the receipt.
    final timer = state.timer;
    if (timer == null || timer.status == TimerStatus.finished) {
      return Future.value();
    }
    return _change(() => timer.finish(now));
  }

  Future<void> retrySession() => _change(() => state.timer, retry: true);

  Future<void> _record(FocusTimer timer, int generation) async {
    try {
      // Durable pending receipt precedes the remote write. A retry reuses its ID.
      await _repository.save(timer);
      if (!_current(generation)) return;
      if ((timer.focusedMilliseconds ?? 0) >= 1000) {
        if (saveSession == null) {
          throw StateError('Session storage unavailable.');
        }
        await saveSession!(timer);
        if (!_current(generation)) return;
      }
      final saved = timer.markRecorded();
      await _repository.save(saved);
      if (_current(generation)) {
        _emit(
          FocusTimerState(
            owner: timer.owner,
            ready: true,
            timer: saved,
            message: (timer.focusedMilliseconds ?? 0) < 1000
                ? 'Sessions shorter than one second are not added to history.'
                : 'Focus session saved.',
          ),
        );
      }
    } catch (_) {
      if (_current(generation)) {
        _emit(
          FocusTimerState(
            owner: timer.owner,
            ready: true,
            timer: timer,
            message: 'Your finished session is waiting to save. Reconnect and retry before starting another timer.',
          ),
        );
      }
    }
  }

  Future<void> _change(
    FutureOr<FocusTimer?> Function() transition, {
    bool retry = false,
  }) {
    if (_disposed ||
        state.busy ||
        !state.ready ||
        state.owner == null ||
        retry != (state.timer?.pendingRecord ?? false)) {
      return Future.value();
    }
    final previous = state;
    final generation = _generation;
    _emit(
      FocusTimerState(
        owner: previous.owner,
        ready: true,
        busy: true,
        timer: previous.timer,
      ),
    );
    return _serial(() async {
      if (!_current(generation)) return;
      try {
        final timer = await transition();
        if (!_current(generation)) return;
        if (timer == null || (!retry && identical(timer, previous.timer))) {
          _emit(previous);
          return;
        }
        if (timer.pendingRecord) {
          await _record(timer, generation);
        } else {
          await _repository.save(timer);
          if (!_current(generation)) return;
          final sampled = timer.at(now);
          if (sampled.pendingRecord) {
            await _record(sampled, generation);
            return;
          }
          _emit(
            FocusTimerState(owner: previous.owner, ready: true, timer: sampled),
          );
        }
      } catch (_) {
        if (_current(generation)) {
          _emit(
            FocusTimerState(
              owner: previous.owner,
              ready: true,
              timer: previous.timer?.at(now),
              message: 'The timer change could not be saved. Refresh the linked record and try again.',
            ),
          );
        }
      }
    });
  }

  /// Serialize removal after in-flight timer writes, including pending receipts.
  Future<void> forgetOwner(String owner) {
    if (state.owner == owner) unawaited(configure(null));
    return _serial(() => _repository.clear(owner));
  }

  /// Explicit recovery for corrupt device storage; never clears another owner.
  Future<void> reset() {
    if (_disposed ||
        state.busy ||
        state.owner == null ||
        state.timer?.pendingRecord == true) {
      return Future.value();
    }
    final owner = state.owner!;
    final previous = state;
    final generation = _generation;
    _emit(FocusTimerState(owner: owner, busy: true, timer: previous.timer));
    return _serial(() async {
      if (!_current(generation)) return;
      try {
        await _repository.clear(owner);
        if (_current(generation)) {
          _emit(FocusTimerState(owner: owner, ready: true));
        }
      } catch (_) {
        if (_current(generation)) {
          _emit(
            FocusTimerState(
              owner: owner,
              ready: previous.ready,
              timer: previous.timer?.at(now),
              message: 'The timer could not be reset. Try again.',
            ),
          );
        }
      }
    });
  }

  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_changes.close());
  }
}
