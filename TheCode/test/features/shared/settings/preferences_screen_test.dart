import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/app/routing/navigation_controller.dart';
import 'package:tarteeb/app/routing/registered_auth_session.dart';
import 'package:tarteeb/core/widgets/app_text_field.dart';
import 'package:tarteeb/features/onboarding/application/default_mode_view_model.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/settings/presentation/preferences_screen.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/reminders/application/reminder_controller.dart';
import 'package:tarteeb/features/shared/reminders/presentation/reminder_lifecycle.dart';
import 'package:tarteeb/features/shared/settings/domain/profile_preferences.dart';

import '../../../support/account_settings_repository.dart';
import '../../../support/default_mode_repository.dart';
import '../../../support/navigation.dart';
import '../../../support/registration_backend.dart';
import '../../../support/reminders.dart';

void main() {
  late MemoryAccountSettingsRepository repository;
  late AccountSettingsViewModel model;
  setUp(() async {
    repository = MemoryAccountSettingsRepository()..owner = 'alice';
    model = AccountSettingsViewModel(repository);
    await model.restore();
  });
  tearDown(() async {
    model.dispose();
    await repository.sessions.close();
  });
  Widget screen({ThemeMode theme = ThemeMode.light, double scale = 1}) =>
      MaterialApp(
        themeMode: theme,
        darkTheme: ThemeData.dark(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: PreferencesScreen(
            model: model,
            onBack: () {},
            onSignOut: () {},
          ),
        ),
      );
  Finder input(String label) => find.descendant(
    of: find.widgetWithText(AppTextField, label),
    matching: find.byType(TextFormField),
  );
  Future<void> edit(WidgetTester tester, String label, String value) async {
    await tester.ensureVisible(input(label));
    await tester.enterText(input(label), value);
    await tester.pumpAndSettle();
  }

  testWidgets('invalid time zone and numeric values never reach persistence', (
    tester,
  ) async {
    await tester.pumpWidget(screen());
    await edit(tester, 'Time zone', 'Not/AZone');
    await edit(tester, 'Session minutes', '0');
    await tapVisible(tester, find.text('Save preferences'));
    expect(find.text('Enter a valid IANA time zone.'), findsOneWidget);
    expect(find.text('Enter a whole number from 1 to 180.'), findsOneWidget);
    expect(repository.writes, 0);
  });
  testWidgets(
    'saved notification preference cancels and restores alarms; denial does not block saving',
    (tester) async {
      await model.save(const PreferencesPatch(notificationsEnabled: true));
      final intents = MemoryReminders();
      final device = FakeNotifications();
      final records = ReminderRecords();
      final controller = ReminderController(
        intents,
        device,
        clock: () => reminderNow,
      );
      addTearDown(controller.dispose);
      await controller.configure(
        owner: 'alice',
        enabled: true,
        timeZone: 'UTC',
        sources: records,
      );
      await controller.save(reminderSource, leadMinutes: 5, minuteOfDay: 540);
      expect(device.alarms, hasLength(1));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reminderControllerProvider.overrideWithValue(controller),
            calendarRepositoryProvider.overrideWithValue(records),
          ],
          child: MaterialApp(
            home: StreamBuilder<AccountSettingsState>(
              stream: model.changes,
              builder: (context, _) => ReminderLifecycle(
                owner: repository.ownerId,
                enabled: model.state.settings.notificationsEnabled,
                timeZone: model.state.settings.timeZone,
                child: PreferencesScreen(
                  model: model,
                  onBack: () {},
                  onSignOut: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Notifications'));
      await tapVisible(tester, find.text('Save preferences'));
      expect(device.alarms, isEmpty);
      expect(intents.items, hasLength(1));
      await tapVisible(tester, find.text('Notifications'));
      await tapVisible(tester, find.text('Save preferences'));
      expect(device.alarms, hasLength(1));
      device.allowed = false;
      await tapVisible(tester, find.text('Notifications'));
      await tapVisible(tester, find.text('Save preferences'));
      await tapVisible(tester, find.text('Notifications'));
      await tapVisible(tester, find.text('Save preferences'));
      expect(model.state.settings.notificationsEnabled, isTrue);
      expect(model.state.saved, isTrue);
      expect(device.alarms, isEmpty);
      expect(intents.items, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'profile name errors are inline and accessible, with normalized save and reload',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(screen());
      await edit(tester, 'Display name', '   ');
      await tapVisible(tester, find.text('Save preferences'));
      expect(repository.writes, 0);
      expect(
        find.bySemanticsLabel('Display name: Enter a display name.'),
        findsOneWidget,
      );
      await edit(tester, 'Display name', 'x' * 81);
      await tapVisible(tester, find.text('Save preferences'));
      expect(find.text('Use 80 characters or fewer.'), findsOneWidget);
      expect(repository.writes, 0);
      await edit(tester, 'Display name', '  آية Smith  ');
      await tapVisible(tester, find.text('Save preferences'));
      expect(model.state.settings.displayName, 'آية Smith');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(screen());
      expect(
        tester.widget<TextFormField>(input('Display name')).controller!.text,
        'آية Smith',
      );
      semantics.dispose();
    },
  );
  testWidgets(
    'failed profile save retains draft and sign-out hides it immediately',
    (tester) async {
      await tester.pumpWidget(screen());
      repository.failWrite = true;
      await edit(tester, 'Display name', 'Unsaved Alice');
      await tapVisible(tester, find.text('Save preferences'));
      expect(
        tester.widget<TextFormField>(input('Display name')).controller!.text,
        'Unsaved Alice',
      );
      expect(model.state.settings.displayName, 'Tarteeb user');
      repository.failWrite = false;
      await tapVisible(tester, find.text('Save preferences'));
      expect(model.state.settings.displayName, 'Unsaved Alice');
      repository.changeOwner(null);
      await tester.pump();
      expect(input('Display name'), findsNothing);
      expect(find.text('Unsaved Alice'), findsNothing);
    },
  );
  testWidgets(
    'Back and system back allow keeping or discarding unsaved changes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      var left = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: PreferencesScreen(
            model: model,
            onBack: () {
              left++;
            },
            onSignOut: () {},
          ),
        ),
      );
      await edit(tester, 'Display name', 'Draft');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Discard unsaved changes?'), findsOneWidget);
      await tapVisible(tester, find.text('Keep editing'));
      expect(left, 0);
      expect(
        tester.widget<TextFormField>(input('Display name')).controller!.text,
        'Draft',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Discard changes'));
      expect(left, 1);
      expect(repository.writes, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'form saves theme, focus, notification and time zone with explicit confirmation',
    (tester) async {
      await tester.pumpWidget(screen());
      await tester.tap(find.byType(DropdownButtonFormField<ThemePreference>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark').last);
      await tester.pumpAndSettle();
      await edit(tester, 'Time zone', 'Africa/Cairo');
      await tapVisible(tester, find.text('Notifications'));
      await edit(tester, 'Session minutes', '45');
      await tapVisible(tester, find.text('Sound'));
      await tapVisible(tester, find.text('Save preferences'));
      expect(find.text('Preferences saved.'), findsOneWidget);
      expect(model.state.settings.theme, ThemePreference.dark);
      expect(model.state.settings.timeZone, 'Africa/Cairo');
      expect(model.state.settings.focus.sessionMinutes, 45);
      expect(model.state.settings.focus.soundEnabled, isFalse);
      expect(model.state.settings.notificationsEnabled, isTrue);
    },
  );
  testWidgets(
    'pending save blocks duplicate taps; failure preserves draft and permits retry',
    (tester) async {
      await tester.pumpWidget(screen());
      await edit(tester, 'Session minutes', '45');
      repository.failWrite = true;
      repository.writeGate = Completer<void>();
      await tester.ensureVisible(find.text('Save preferences'));
      await tester.tap(find.text('Save preferences'));
      await tester.pump();
      expect(find.text('Saving preferences'), findsOneWidget);
      expect(
        tester
            .widgetList<AppTextField>(find.byType(AppTextField))
            .every((field) => !field.enabled),
        isTrue,
      );
      expect(
        tester.widget<PopScope<Object?>>(find.byType(PopScope<Object?>)).canPop,
        isFalse,
      );
      repository.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be confirmed'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(input('Session minutes')).controller!.text,
        '45',
      );
      expect(model.state.settings.focus.sessionMinutes, 25);
      repository.failWrite = false;
      await tapVisible(tester, find.text('Save preferences'));
      expect(repository.writes, 2);
      expect(model.state.settings.focus.sessionMinutes, 45);
    },
  );
  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('preferences fit narrow $theme display at large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(screen(theme: theme, scale: 3));
      await edit(tester, 'Session minutes', '45');
      await tapVisible(tester, find.text('Save preferences'));
      expect(tester.takeException(), isNull);
      expect(find.text('Preferences saved.'), findsOneWidget);
    });
  }
  testWidgets('restore screen exposes error and explicit retry', (
    tester,
  ) async {
    repository.changeOwner('bob');
    repository.failRead = true;
    await model.restore();
    await tester.pumpWidget(
      MaterialApp(
        home: PreferencesRestoreScreen(model: model, onSignOut: () {}),
      ),
    );
    expect(find.textContaining('could not be loaded'), findsOneWidget);
    repository.failRead = false;
    await tapVisible(tester, find.text('Retry'));
    expect(model.state.ready, isTrue);
  });
  testWidgets(
    'profile restoration gates routes; tab changes persist before navigation and logout clears state',
    (tester) async {
      final backend = MemoryRegistrationBackend();
      final accounts = AccountRegistrationRepository(backend);
      await accounts.register(email: 'a@example.test', password: 'secret');
      final owner = accounts.readyOwnerId!;
      final modes = MemoryDefaultModeRepository(accounts: accounts)
        ..modes[owner] = TaskMode.campus;
      final preferences = MemoryAccountSettingsRepository(accounts: accounts)
        ..profiles[owner] = {
          'defaultMode': 'campus',
          'lastMode': 'personal',
          'theme': 'dark',
        };
      preferences.readGate = Completer<void>();
      final settings = AccountSettingsViewModel(preferences);
      final auth = RegisteredAuthSession(accounts);
      final navigation = NavigationController(
        auth: auth,
        store: MemoryNavigationStore(),
        defaultMode: DefaultModeViewModel(modes),
        preferences: settings,
      );
      addTearDown(() async {
        navigation.dispose();
        settings.dispose();
        auth.dispose();
        accounts.dispose();
        await backend.changes.close();
        await modes.sessions.close();
        await preferences.sessions.close();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            registrationRepositoryProvider.overrideWithValue(accounts),
          ],
          child: TarteebApp(navigation: navigation),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Restoring your preferences'), findsOneWidget);
      expect(find.text('Your personal day'), findsNothing);
      preferences.readGate!.complete();
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      expect(router.routeInformationProvider.value.uri.path, '/personal');
      preferences.writeGate = Completer<void>();
      preferences.failWrite = true;
      preferences.commitBeforeFailure = true;
      await tester.tap(find.text('Campus').last);
      await tester.pump();
      expect(router.routeInformationProvider.value.uri.path, '/personal');
      preferences.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be confirmed'), findsOneWidget);
      preferences.failWrite = false;
      // A failed acknowledgement may still have committed Campus remotely.
      expect(preferences.profiles[owner]!['lastMode'], 'campus');
      await tester.tap(find.text('Personal').last);
      await tester.pumpAndSettle();
      expect(preferences.profiles[owner]!['lastMode'], 'personal');
      expect(find.textContaining('could not be confirmed'), findsNothing);
      await tester.tap(find.text('Campus').last);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/campus');
      expect(preferences.profiles[owner]!['lastMode'], 'campus');
      router.go('/');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/campus');
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      expect(settings.state.settings.theme, ThemePreference.system);
      expect(find.text('Your personal day'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
