import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../features/shared/settings/data/preferences_settings_repository.dart';
import '../../features/shared/settings/domain/settings_repository.dart';
import '../../features/shared/tasks/domain/task_mode.dart';
import 'app_routes.dart';

class NavigationSnapshot {
  const NavigationSnapshot({
    this.onboarded = false,
    this.location = AppRoutes.campusPath,
  });
  final bool onboarded;
  final String location;
}

abstract interface class NavigationStore {
  Future<NavigationSnapshot> read();
  Future<void> write(NavigationSnapshot snapshot);
}

/// Stores UI preferences only, not authentication claims or credentials.
class PreferencesNavigationStore implements NavigationStore {
  PreferencesNavigationStore({
    required String namespace,
    SettingsRepository? settings,
  }) : _key = 'tarteeb.$namespace.navigation.v1',
       _settings =
           settings ?? PreferencesSettingsRepository(namespace: namespace);
  final String _key;
  final SettingsRepository _settings;
  final _preferences = SharedPreferencesAsync();

  @override
  Future<NavigationSnapshot> read() async {
    final raw = (await _preferences.getAll(allowList: {_key}))[_key];
    final mode = (await _settings.read()).selectedMode;
    final fallback = mode == TaskMode.personal
        ? AppRoutes.personalPath
        : AppRoutes.campusPath;
    final defaults = NavigationSnapshot(location: fallback);
    if (raw is! String) return defaults;
    try {
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return defaults;
      final location = AppRoutes.destination(
        data['location'] is String ? data['location'] as String : null,
      );
      return NavigationSnapshot(
        onboarded: data['onboarded'] == true,
        location:
            location != null &&
                (location == fallback || location.startsWith('$fallback/'))
            ? location
            : fallback,
      );
    } on FormatException {
      return defaults;
    }
  }

  @override
  Future<void> write(NavigationSnapshot snapshot) async {
    final location =
        AppRoutes.destination(snapshot.location) ?? AppRoutes.campusPath;
    await _settings.setSelectedMode(
      location == AppRoutes.personalPath ||
              location.startsWith('${AppRoutes.personalPath}/')
          ? TaskMode.personal
          : TaskMode.campus,
    );
    await _preferences.setString(
      _key,
      jsonEncode({'onboarded': snapshot.onboarded, 'location': location}),
    );
  }
}
