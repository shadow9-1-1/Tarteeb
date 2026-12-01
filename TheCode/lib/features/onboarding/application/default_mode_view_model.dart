import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/tasks/domain/task_mode.dart';
import '../domain/default_mode_repository.dart';

final defaultModeRepositoryProvider = Provider<DefaultModeRepository?>(
  (ref) => null,
);

enum DefaultModeStatus {
  signedOut,
  loading,
  choosing,
  saving,
  ready,
  loadFailed,
}

class DefaultModeState {
  const DefaultModeState(this.status, {this.selected, this.message});
  final DefaultModeStatus status;
  final TaskMode? selected;
  final String? message;
  bool get busy =>
      status == DefaultModeStatus.loading || status == DefaultModeStatus.saving;
  bool get ready => status == DefaultModeStatus.ready;
}

/// Session-bound state. A change of account invalidates all pending responses.
class DefaultModeViewModel {
  DefaultModeViewModel(this.repository) {
    _subscription = repository.sessionChanges.listen((_) => _sessionChanged());
    _sessionChanged();
  }
  final DefaultModeRepository repository;
  final _changes = StreamController<DefaultModeState>.broadcast(sync: true);
  late final StreamSubscription<String?> _subscription;
  DefaultModeState state = const DefaultModeState(DefaultModeStatus.signedOut);
  Stream<DefaultModeState> get changes => _changes.stream;
  String? _owner;
  int _generation = 0;
  bool _disposed = false;

  void _emit(DefaultModeState next) {
    if (_disposed) return;
    state = next;
    _changes.add(next);
  }

  void _sessionChanged() {
    if (_owner == repository.ownerId) return;
    _owner = repository.ownerId;
    _generation++;
    _emit(const DefaultModeState(DefaultModeStatus.signedOut));
    if (_owner != null) unawaited(load());
  }

  bool _current(int generation) =>
      !_disposed &&
      generation == _generation &&
      _owner != null &&
      repository.ownerId == _owner;

  Future<void> load() async {
    if (_disposed || _owner == null || state.busy) return;
    final generation = ++_generation;
    _emit(const DefaultModeState(DefaultModeStatus.loading));
    try {
      final mode = await repository.read();
      if (!_current(generation)) return;
      _emit(
        DefaultModeState(
          mode == null ? DefaultModeStatus.choosing : DefaultModeStatus.ready,
          selected: mode,
        ),
      );
    } catch (_) {
      if (_current(generation)) {
        _emit(
          const DefaultModeState(
            DefaultModeStatus.loadFailed,
            message: 'Your default mode could not be loaded. Check your connection and retry.',
          ),
        );
      }
    }
  }

  void choose(TaskMode mode) {
    if (state.status != DefaultModeStatus.choosing || _disposed) return;
    _emit(DefaultModeState(DefaultModeStatus.choosing, selected: mode));
  }

  Future<void> save() async {
    if (state.status != DefaultModeStatus.choosing || _disposed) return;
    final mode = state.selected;
    if (mode == null) {
      _emit(
        const DefaultModeState(
          DefaultModeStatus.choosing,
          message: 'Choose Campus or Personal to continue.',
        ),
      );
      return;
    }
    final generation = _generation;
    _emit(DefaultModeState(DefaultModeStatus.saving, selected: mode));
    try {
      final saved = await repository.select(mode);
      if (_current(generation)) {
        _emit(DefaultModeState(DefaultModeStatus.ready, selected: saved));
      }
    } catch (_) {
      if (_current(generation)) {
        _emit(
          DefaultModeState(
            DefaultModeStatus.choosing,
            selected: mode,
            message: 'Your choice could not be confirmed. Check your connection and retry.',
          ),
        );
      }
    }
  }

  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_subscription.cancel());
    unawaited(_changes.close());
  }
}
