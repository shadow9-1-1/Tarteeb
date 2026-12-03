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
  FocusTimerViewModel(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final FocusTimerRepository _repository;
  final DateTime Function() _clock;
  final _changes = StreamController<FocusTimerState>.broadcast(sync: true);
  Stream<FocusTimerState> get changes => _changes.stream;
  FocusTimerState _state = const FocusTimerState();
  FocusTimerState get state => _state;
  DateTime get now => _clock().toUtc();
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
          _emit(
            FocusTimerState(owner: owner, ready: true, timer: timer?.at(now)),
          );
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
    _emit(
      FocusTimerState(
        owner: state.owner,
        ready: true,
        timer: state.timer?.at(now),
        message: state.message,
      ),
    );
  }

  Future<void> start(TaskMode mode, FocusPhase phase, FocusSettings settings) =>
      _change(() {
        final current = state.timer?.at(now);
        if (current != null && current.status != TimerStatus.finished) {
          return current;
        }
        return FocusTimer.start(
          owner: state.owner!,
          mode: mode,
          phase: phase,
          settings: settings,
          now: now,
        );
      });
  Future<void> pause() => _change(() => state.timer?.pause(now));
  Future<void> resume() => _change(() => state.timer?.resume(now));
  Future<void> finish() => _change(() => state.timer?.finish());

  Future<void> _change(FocusTimer? Function() transition) {
    if (_disposed || state.busy || !state.ready || state.owner == null) {
      return Future.value();
    }
    final previous = state;
    final timer = transition();
    if (timer == null) return Future.value();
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
        await _repository.save(timer);
        if (_current(generation)) {
          _emit(
            FocusTimerState(
              owner: previous.owner,
              ready: true,
              timer: timer.at(now),
            ),
          );
        }
      } catch (_) {
        if (_current(generation)) {
          _emit(
            FocusTimerState(
              owner: previous.owner,
              ready: true,
              timer: previous.timer?.at(now),
              message:
                  'The timer change could not be saved. Try the action again.',
            ),
          );
        }
      }
    });
  }

  /// Explicit recovery for corrupt device storage; never clears another owner.
  Future<void> reset() {
    if (_disposed || state.busy || state.owner == null) return Future.value();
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
