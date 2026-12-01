import 'app_settings.dart';
import 'profile_preferences.dart';

abstract interface class AccountSettingsRepository {
  String? get ownerId;
  Stream<String?> get sessionChanges;
  Future<AppSettings> read();
  Future<AppSettings> update(PreferencesPatch patch);
}

class PreferencesFailure implements Exception {
  const PreferencesFailure(this.message);
  final String message;
}
