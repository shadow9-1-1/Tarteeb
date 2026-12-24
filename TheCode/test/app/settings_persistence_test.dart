import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/features/shared/settings/application/settings_providers.dart';
import 'package:tarteeb/features/shared/settings/data/preferences_settings_repository.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../support/navigation.dart';

void main() {
  setUp(mockNavigationPreferences);

  testWidgets(
    'theme and mode survive complete app recreation; theme updates live',
    (tester) async {
      const config = AppConfig(AppEnvironment.development);
      await tester.pumpWidget(createApp(config));
      await enterDemo(tester);
      await tester.tap(find.byTooltip('Tasks'));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      await container
          .read(settingsActionsProvider)
          .setTheme(ThemePreference.dark);
      await container
          .read(settingsActionsProvider)
          .setFocus(FocusSettings(sessionMinutes: 45));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      expect(
        (await PreferencesSettingsRepository(
          namespace: 'development',
        ).read()).selectedMode,
        TaskMode.personal,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(createApp(config));
      await tester.pumpAndSettle();
      // A persisted preference never restores an authenticated session.
      expect(find.text('Enter demo workspace'), findsOneWidget);
      await enterDemo(tester);
      expect(find.byTooltip('Tools'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Home').first);
      expect(find.text('View Tasks'), findsOneWidget);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      final restarted = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(
        (await restarted.read(focusSettingsProvider.future)).sessionMinutes,
        45,
      );
      await restarted
          .read(settingsActionsProvider)
          .setTheme(ThemePreference.light);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );
    },
  );
}
