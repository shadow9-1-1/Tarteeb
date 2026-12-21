import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../features/onboarding/application/default_mode_view_model.dart';
import '../../features/shared/tasks/domain/task_mode.dart';
import '../../features/shared/settings/application/account_settings_view_model.dart';

import 'app_routes.dart';
import 'auth_session.dart';
import 'navigation_store.dart';

class NavigationController extends ChangeNotifier {
  NavigationController({
    required this.auth,
    required this.store,
    this.defaultMode,
    this.preferences,
  }) {
    auth.addListener(_authChanged);
    _modeChanges = defaultMode?.changes.listen(_modeChanged);
    _preferenceChanges = preferences?.changes.listen((_) => _changed());
  }
  final AuthSession auth;
  final NavigationStore store;
  final DefaultModeViewModel? defaultMode;
  final AccountSettingsViewModel? preferences;
  StreamSubscription<AccountSettingsState>? _preferenceChanges;
  StreamSubscription<DefaultModeState>? _modeChanges;
  bool ready = false;
  bool startupFailed = false;
  bool busy = false;
  String? errorMessage;
  NavigationSnapshot _snapshot = const NavigationSnapshot();
  bool _disposed = false;
  int _authGeneration = 0;
  String? _cachedLanding;
  Future<void>? _initialization;
  Future<void> _writes = Future.value();

  bool get onboarded => defaultMode != null && auth.isAuthenticated
      ? defaultMode!.state.ready
      : _snapshot.onboarded;
  String get lastLocation => defaultMode != null && auth.isAuthenticated
      ? ((preferences?.state.ready == true
                    ? preferences!.state.settings.selectedMode
                    : defaultMode!.state.selected) ==
                TaskMode.personal
            ? AppRoutes.personalPath
            : AppRoutes.campusPath)
      : _snapshot.location;

  Future<void> initialize() => _initialization ??= _initialize();
  Future<void> _initialize() async {
    try {
      final snapshot = await store.read();
      await auth.restore();
      if (_disposed) return;
      _snapshot = NavigationSnapshot(
        onboarded: snapshot.onboarded,
        location:
            AppRoutes.destination(snapshot.location) ?? AppRoutes.campusPath,
      );
      ready = true;
      if (defaultMode != null) _modeChanged(defaultMode!.state);
      if (defaultMode == null && auth.isAuthenticated) {
        unawaited(preferences?.restore());
      }
    } catch (_) {
      startupFailed = true;
    }
    _changed();
  }

  Future<void> retryStartup() {
    startupFailed = false;
    _initialization = null;
    _changed();
    return initialize();
  }

  Future<void> completeOnboarding({String? location}) => _perform(() async {
    final next = NavigationSnapshot(
      onboarded: true,
      location: AppRoutes.destination(location) ?? lastLocation,
    );
    await _save(next);
    _snapshot = next;
  }, 'Your setup could not be saved. Please try again.');

  Future<void> signIn() =>
      _perform(auth.signIn, 'Sign-in failed. Please try again.');
  Future<void> signOut() =>
      _perform(auth.signOut, 'Sign-out failed. Please try again.');

  Future<void> _perform(Future<void> Function() action, String failure) async {
    if (busy || _disposed) return;
    busy = true;
    errorMessage = null;
    _changed();
    try {
      await action();
    } catch (_) {
      errorMessage = failure;
    } finally {
      busy = false;
      _changed();
    }
  }

  Future<void> _save(NavigationSnapshot snapshot) {
    // Serialize writes so rapid tab switching cannot restore an older tab.
    final write = _writes.then((_) => store.write(snapshot));
    _writes = write.catchError((Object _) {});
    return write;
  }

  Future<void> remember(String location) async {
    // Authenticated defaults belong to the profile, never shared device history.
    if (defaultMode != null) return;
    final safe = AppRoutes.destination(location);
    if (!ready ||
        !auth.isAuthenticated ||
        safe == null ||
        safe == lastLocation) {
      return;
    }
    _snapshot = NavigationSnapshot(onboarded: onboarded, location: safe);
    try {
      await _save(_snapshot);
    } catch (_) {
      errorMessage = 'Your last screen could not be saved for the next launch.';
      _changed();
    }
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _authChanged() {
    _authGeneration++;
    _cachedLanding = null;
    _changed();
  }

  // Only an implicit startup destination follows a newer mode from the server.
  // Deep links and subsequent navigation always keep the user's destination.
  String startupLocation(String? requested) {
    _cachedLanding = requested == null && preferences?.state.fromCache == true
        ? lastLocation
        : null;
    return requested ?? lastLocation;
  }

  String? reconcileStartupLocation(String location) {
    if (_cachedLanding == null) return null;
    if (location != _cachedLanding) {
      _cachedLanding = null;
    } else if (preferences?.state.confirmed == true) {
      _cachedLanding = null;
      if (location != lastLocation) return lastLocation;
    }
    return null;
  }

  void _modeChanged(DefaultModeState state) {
    if (state.ready) unawaited(preferences?.restore());
    if (ready && state.ready && !_snapshot.onboarded) {
      // Remember that this device has entered the app so logout/relaunch shows
      // sign-in. Never copy an account's default mode into device preferences.
      _snapshot = NavigationSnapshot(
        onboarded: true,
        location: _snapshot.location,
      );
      // This optional introduction flag must not block the confirmed profile.
      unawaited(_save(_snapshot).catchError((Object _) {}));
    }
    _changed();
  }

  bool get canSelectMode =>
      !_disposed &&
      ready &&
      onboarded &&
      !busy &&
      auth.isAuthenticated &&
      (preferences?.canSave ?? true);

  Future<bool> selectMode(TaskMode mode) async {
    if (!canSelectMode) return false;
    final generation = _authGeneration;
    final saved = await (preferences?.selectMode(mode) ?? Future.value(true));
    return saved && canSelectMode && generation == _authGeneration;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_modeChanges?.cancel());
    unawaited(_preferenceChanges?.cancel());
    defaultMode?.dispose();
    auth.removeListener(_authChanged);
    super.dispose();
  }
}
