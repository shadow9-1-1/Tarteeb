import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/routing/navigation_controller.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/onboarding/application/default_mode_view_model.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/settings/application/settings_providers.dart';
import 'package:tarteeb/features/shared/settings/data/preferences_account_settings_cache.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/settings/presentation/profile_name_field.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../support/account_settings_repository.dart';
import '../support/default_mode_repository.dart';
import '../support/navigation.dart';

void main() {
  setUp(mockNavigationPreferences);
  late MemoryAccountSettingsRepository repository;
  late ProviderContainer container;
  late NavigationController navigation;

  Future<void> launch(WidgetTester tester, {String? location}) async {
    final cache = PreferencesAccountSettingsCache(namespace: 'test');
    await cache.write(
      'alice',
      AppSettings(
        selectedMode: TaskMode.personal,
        theme: ThemePreference.dark,
        focus: FocusSettings(sessionMinutes: 45),
      ),
    );
    repository = MemoryAccountSettingsRepository()
      ..owner = 'alice'
      ..profiles['alice'] = {
        'displayName': 'Alice',
        'lastMode': 'campus',
        'theme': 'light',
      }
      ..readGate = Completer<void>();
    final modes = MemoryDefaultModeRepository()
      ..owner = 'alice'
      ..modes['alice'] = TaskMode.campus;
    container = ProviderContainer(
      overrides: [
        taskRepositoryProvider.overrideWithValue(InMemoryTaskRepository([])),
        accountSettingsCacheProvider.overrideWithValue(cache),
        accountSettingsRepositoryProvider.overrideWithValue(repository),
      ],
    );
    navigation = NavigationController(
      auth: TestAuthSession(),
      store: MemoryNavigationStore(),
      defaultMode: DefaultModeViewModel(modes),
      preferences: container.read(accountSettingsViewModelProvider),
    );
    addTearDown(() async {
      navigation.dispose();
      navigation.auth.dispose();
      await repository.sessions.close();
      await modes.sessions.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            final theme = ref.watch(themePreferenceProvider).asData?.value;
            return TarteebApp(
              navigation: navigation,
              initialLocation: location,
              themeMode: switch (theme) {
                ThemePreference.dark => ThemeMode.dark,
                ThemePreference.light => ThemeMode.light,
                _ => ThemeMode.system,
              },
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  String path(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .routeInformationProvider
          .value
          .uri
          .path;

  testWidgets(
    'cached workspace opens before profile refresh and follows newer server settings',
    (tester) async {
      await launch(tester);
      expect(repository.reads, 1);
      expect(path(tester), '/personal');
      expect(find.text('Task Groups'), findsOneWidget);
      expect(navigation.canSelectMode, isFalse);
      expect(find.byTooltip('Home'), findsOneWidget);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      expect(
        (await container.read(focusSettingsProvider.future)).sessionMinutes,
        45,
      );
      repository.readGate!.complete();
      await tester.pumpAndSettle();
      expect(path(tester), '/campus');
      expect(find.byTooltip('Home'), findsOneWidget);
      expect(navigation.canSelectMode, isTrue);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );
      expect(repository.writes, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets('refresh leaves an explicit destination alone', (tester) async {
    await launch(tester, location: '/personal');
    expect(path(tester), '/personal');
    repository.readGate!.complete();
    await tester.pumpAndSettle();
    expect(path(tester), '/personal');
    expect(navigation.lastLocation, '/campus');
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets(
    'retry keeps the workspace and waits for the actual profile before editing',
    (tester) async {
      await launch(tester);
      repository.failRead = true;
      repository.readGate!.complete();
      await tester.pumpAndSettle();
      expect(path(tester), '/personal');
      expect(find.textContaining('Using preferences saved'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Tools'));
      await tester.tap(find.byTooltip('Preferences'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileNameField), findsNothing);
      repository.failRead = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ProfileNameField>(find.byType(ProfileNameField))
            .controller
            .text,
        'Alice',
      );
      expect(repository.reads, 2);
      expect(repository.writes, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );
}
