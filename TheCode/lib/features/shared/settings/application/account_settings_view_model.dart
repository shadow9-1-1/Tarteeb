import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/account_settings_repository.dart';
import '../domain/app_settings.dart';
import '../domain/profile_preferences.dart';
import '../../tasks/domain/task_mode.dart';

final accountSettingsRepositoryProvider = Provider<AccountSettingsRepository?>(
  (ref) => null,
);
final accountSettingsViewModelProvider = Provider<AccountSettingsViewModel?>((
  ref,
) {
  final repository = ref.watch(accountSettingsRepositoryProvider);
  if (repository == null) return null;
  final model = AccountSettingsViewModel(repository);
  ref.onDispose(model.dispose);
  return model;
});
final accountSettingsStateProvider = StreamProvider<AccountSettingsState>((
  ref,
) {
  final model = ref.watch(accountSettingsViewModelProvider);
  if (model == null) {
    return Stream.value(
      const AccountSettingsState(AccountSettingsStatus.signedOut),
    );
  }
  return Stream<AccountSettingsState>.multi((controller) {
    final subscription = model.changes.listen(
      controller.add,
      onError: controller.addError,
    );
    controller.add(model.state);
    controller.onCancel = subscription.cancel;
  });
});

enum AccountSettingsStatus { signedOut, waiting, loading, ready, failed }

class AccountSettingsState {
  const AccountSettingsState(
    this.status, {
    this.settings = const AppSettings(),
    this.saving = false,
    this.message,
    this.saved = false,
  });
  final AccountSettingsStatus status;
  final AppSettings settings;
  final bool saving, saved;
  final String? message;
  bool get ready => status == AccountSettingsStatus.ready;
}

/// Restoration starts after mode onboarding; profile data never crosses sessions.
class AccountSettingsViewModel {
  AccountSettingsViewModel(this.repository) {
    _subscription = repository.sessionChanges.listen((_) => _sessionChanged());
    _sessionChanged();
  }
  final AccountSettingsRepository repository;
  final _changes = StreamController<AccountSettingsState>.broadcast(sync: true);
  late final StreamSubscription<String?> _subscription;
  Stream<AccountSettingsState> get changes => _changes.stream;
  AccountSettingsState state = const AccountSettingsState(
    AccountSettingsStatus.signedOut,
  );
  String? _owner;
  int _generation = 0;
  bool _disposed = false;
  void _emit(AccountSettingsState value) {
    if (_disposed) return;
    state = value;
    _changes.add(value);
  }

  void _sessionChanged() {
    if (_owner == repository.ownerId) return;
    _owner = repository.ownerId;
    _generation++;
    _emit(
      AccountSettingsState(
        _owner == null
            ? AccountSettingsStatus.signedOut
            : AccountSettingsStatus.waiting,
      ),
    );
  }

  bool _current(int generation) =>
      !_disposed &&
      generation == _generation &&
      _owner != null &&
      _owner == repository.ownerId;
  Future<void> restore() async {
    if (_disposed ||
        _owner == null ||
        state.ready ||
        state.status == AccountSettingsStatus.loading) {
      return;
    }
    final generation = _generation;
    _emit(const AccountSettingsState(AccountSettingsStatus.loading));
    try {
      final settings = await repository.read();
      if (_current(generation)) {
        _emit(
          AccountSettingsState(AccountSettingsStatus.ready, settings: settings),
        );
      }
    } catch (_) {
      if (_current(generation)) {
        _emit(
          const AccountSettingsState(
            AccountSettingsStatus.failed,
            message: 'Your preferences could not be loaded. Check your connection and retry.',
          ),
        );
      }
    }
  }

  /// An explicit switch changes only the latest mode, never account identity or
  /// the initial default. An uncertain write must be confirmed even for a no-op.
  Future<bool> selectMode(TaskMode mode) async {
    if (!_current(_generation) || !state.ready || state.saving) return false;
    if (state.settings.selectedMode == mode && state.message == null) {
      return true;
    }
    return save(PreferencesPatch(mode: mode));
  }

  Future<bool> save(PreferencesPatch patch) async {
    if (!_current(_generation) || !state.ready || state.saving) return false;
    final generation = _generation;
    final previous = state.settings;
    try {
      patch.toFields();
    } on FormatException catch (error) {
      _emit(
        AccountSettingsState(
          AccountSettingsStatus.ready,
          settings: previous,
          message: error.message,
        ),
      );
      return false;
    }
    _emit(
      AccountSettingsState(
        AccountSettingsStatus.ready,
        settings: previous,
        saving: true,
      ),
    );
    try {
      final settings = await repository.update(patch);
      if (!_current(generation)) return false;
      _emit(
        AccountSettingsState(
          AccountSettingsStatus.ready,
          settings: settings,
          saved: true,
        ),
      );
      return true;
    } catch (_) {
      if (_current(generation)) {
        _emit(
          AccountSettingsState(
            AccountSettingsStatus.ready,
            settings: previous,
            message: 'Your preferences could not be confirmed. Check your connection and retry.',
          ),
        );
      }
      return false;
    }
  }

  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_subscription.cancel());
    unawaited(_changes.close());
  }
}
