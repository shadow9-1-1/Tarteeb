import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/account_settings_repository.dart';
import '../domain/app_settings.dart';
import '../domain/profile_preferences.dart';
import '../../tasks/domain/task_mode.dart';

final accountSettingsRepositoryProvider = Provider<AccountSettingsRepository?>(
  (ref) => null,
);
final accountSettingsCacheProvider = Provider<AccountSettingsCache?>(
  (ref) => null,
);
final accountSettingsViewModelProvider = Provider<AccountSettingsViewModel?>((
  ref,
) {
  final repository = ref.watch(accountSettingsRepositoryProvider);
  if (repository == null) return null;
  final model = AccountSettingsViewModel(
    repository,
    cache: ref.watch(accountSettingsCacheProvider),
  );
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

enum AccountSettingsStatus {
  signedOut,
  waiting,
  loading,
  refreshing,
  refreshFailed,
  ready,
  failed,
}

class AccountSettingsState {
  const AccountSettingsState(
    this.status, {
    this.settings = const AppSettings(),
    this.saving = false,
    this.message,
    this.saved = false,
    this.cacheWriteFailed = false,
  });
  final AccountSettingsStatus status;
  final AppSettings settings;
  final bool saving, saved, cacheWriteFailed;
  final String? message;
  bool get fromCache =>
      status == AccountSettingsStatus.refreshing ||
      status == AccountSettingsStatus.refreshFailed;
  bool get confirmed => status == AccountSettingsStatus.ready;
  bool get ready => confirmed || fromCache;
}

/// Restoration starts after mode onboarding; profile data never crosses sessions.
class AccountSettingsViewModel {
  AccountSettingsViewModel(this.repository, {this.cache}) {
    _subscription = repository.sessionChanges.listen((_) => _sessionChanged());
    _sessionChanged();
  }
  final AccountSettingsRepository repository;
  final AccountSettingsCache? cache;
  Future<AppSettings?>? _startupSettings;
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
    // Overlap local I/O with onboarding. Only restore() can open the workspace.
    _startupSettings = _owner == null || cache == null
        ? null
        : _readCache(_owner!);
    _emit(
      AccountSettingsState(
        _owner == null
            ? AccountSettingsStatus.signedOut
            : AccountSettingsStatus.waiting,
      ),
    );
  }

  Future<AppSettings?> _readCache(String owner) async {
    try {
      return await cache!
          .read(owner)
          .timeout(const Duration(milliseconds: 500));
    } catch (_) {
      return null;
    }
  }

  Future<bool> _cacheConfirmed(String owner, AppSettings settings) async {
    try {
      await cache?.write(owner, settings).timeout(const Duration(seconds: 1));
      return true;
    } catch (_) {
      // A local failure cannot roll back a confirmed profile transaction.
      return false;
    }
  }

  bool _current(int generation) =>
      !_disposed &&
      generation == _generation &&
      _owner != null &&
      _owner == repository.ownerId;

  bool get canSave => _current(_generation) && state.confirmed && !state.saving;

  Future<void> restore() async {
    if (!_current(_generation) ||
        state.confirmed ||
        state.status == AccountSettingsStatus.refreshing ||
        state.status == AccountSettingsStatus.loading) {
      return;
    }
    final generation = _generation;
    final owner = _owner!;
    AppSettings? cached = state.fromCache ? state.settings : null;
    if (cached == null) {
      _emit(const AccountSettingsState(AccountSettingsStatus.loading));
      final startup = _startupSettings;
      _startupSettings = null;
      if (startup != null) cached = await startup;
      if (!_current(generation)) return;
    }
    if (cached != null) {
      _emit(
        AccountSettingsState(
          AccountSettingsStatus.refreshing,
          settings: cached,
        ),
      );
    }
    try {
      final settings = await repository.read();
      if (!_current(generation)) return;
      final stored = await _cacheConfirmed(owner, settings);
      if (_current(generation)) {
        _emit(
          AccountSettingsState(
            AccountSettingsStatus.ready,
            settings: settings,
            cacheWriteFailed: !stored,
          ),
        );
      }
    } catch (_) {
      if (_current(generation)) {
        _emit(
          cached != null
              ? AccountSettingsState(
                  AccountSettingsStatus.refreshFailed,
                  settings: cached,
                )
              : const AccountSettingsState(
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
    if (!canSave) return false;
    if (state.settings.selectedMode == mode && state.message == null) {
      return true;
    }
    return save(PreferencesPatch(mode: mode));
  }

  Future<bool> save(PreferencesPatch patch) async {
    if (!canSave) return false;
    final generation = _generation;
    final owner = _owner!;
    final previous = state.settings;
    final cacheWriteFailed = state.cacheWriteFailed;
    try {
      patch.toFields();
    } on FormatException catch (error) {
      _emit(
        AccountSettingsState(
          AccountSettingsStatus.ready,
          settings: previous,
          cacheWriteFailed: cacheWriteFailed,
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
      final stored = await _cacheConfirmed(owner, settings);
      if (!_current(generation)) return false;
      _emit(
        AccountSettingsState(
          AccountSettingsStatus.ready,
          settings: settings,
          saved: true,
          cacheWriteFailed: !stored,
        ),
      );
      return true;
    } catch (_) {
      if (_current(generation)) {
        _emit(
          AccountSettingsState(
            AccountSettingsStatus.ready,
            settings: previous,
            cacheWriteFailed: cacheWriteFailed,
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
