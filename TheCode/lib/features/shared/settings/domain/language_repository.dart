enum AppLanguage { system, en, ar }

/// null identifies the public workspace on this device.
abstract interface class LanguageRepository {
  Future<AppLanguage> read(String? owner);
  Future<void> write(String? owner, AppLanguage language);
  Future<void> clear(String owner);
}
