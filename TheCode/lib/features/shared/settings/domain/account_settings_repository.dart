import 'app_settings.dart';
import 'profile_preferences.dart';

abstract interface class AccountSettingsRepository {
  String? get ownerId;
  Stream<String?> get sessionChanges;
  Future<AppSettings> read();
  Future<AppSettings> update(PreferencesPatch patch);
}

/// Only confirmed preferences, scoped to the authenticated account.
abstract interface class AccountSettingsCache {
  Future<AppSettings?> read(String owner);
  Future<void> write(String owner, AppSettings settings);
  Future<void> clear(String owner);
}

class PreferencesFailure implements Exception {
  const PreferencesFailure(this.message);
  final String message;
}
