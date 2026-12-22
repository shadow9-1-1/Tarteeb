import 'dart:async';

import '../features/shared/focus/presentation/focus_lifecycle.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_theme.dart';
import '../core/l10n/app_strings.dart';
import '../features/shared/settings/domain/language_repository.dart';
import '../features/shared/settings/presentation/language_menu.dart';
import '../core/diagnostics/runtime_error_boundary.dart';
import '../features/onboarding/domain/default_mode_repository.dart';
import '../features/onboarding/application/default_mode_view_model.dart';
import '../features/shared/settings/application/account_settings_view_model.dart';
import '../features/shared/settings/domain/settings_repository.dart';
import '../features/shared/reminders/presentation/reminder_lifecycle.dart';
import 'routing/app_router.dart';
import 'routing/auth_session.dart';
import 'routing/registered_auth_session.dart';
import '../features/shared/registration/domain/registration_repository.dart';
import 'routing/navigation_controller.dart';
import 'routing/navigation_store.dart';

class TarteebApp extends StatefulWidget {
  const TarteebApp({
    this.workspaceLabel = 'Demo workspace · Sample data only',
    this.themeMode = ThemeMode.system,
    this.demoAccessEnabled = false,
    this.navigation,
    this.registrationRepository,
    this.defaultModeRepository,
    this.accountPreferences,
    this.settingsRepository,
    this.preferenceNamespace,
    this.initialLocation,
    super.key,
  });
  final String workspaceLabel;
  final ThemeMode themeMode;
  final bool demoAccessEnabled;

  /// Injected controllers are owned and disposed by the caller.
  final NavigationController? navigation;
  final RegistrationRepository? registrationRepository;
  final DefaultModeRepository? defaultModeRepository;
  final AccountSettingsViewModel? accountPreferences;
  final SettingsRepository? settingsRepository;
  final String? preferenceNamespace;
  final String? initialLocation;

  @override
  State<TarteebApp> createState() => _TarteebAppState();
}

class _TarteebAppState extends State<TarteebApp> {
  late final NavigationController _navigation;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _navigation =
        widget.navigation ??
        NavigationController(
          preferences: widget.accountPreferences,
          defaultMode: widget.defaultModeRepository == null
              ? null
              : DefaultModeViewModel(widget.defaultModeRepository!),
          auth: widget.registrationRepository != null
              ? RegisteredAuthSession(widget.registrationRepository!)
              : widget.demoAccessEnabled
              ? DemoAuthSession()
              : SignedOutAuthSession(),
          store: PreferencesNavigationStore(
            namespace:
                widget.preferenceNamespace ??
                (widget.demoAccessEnabled ? 'development' : 'production'),
            settings: widget.settingsRepository,
          ),
        );
    _router = createAppRouter(
      navigation: _navigation,
      workspaceLabel: widget.workspaceLabel,
      demoAccessEnabled: widget.demoAccessEnabled,
      initialLocation: widget.initialLocation,
    );
    _router.routerDelegate.addListener(_rememberLocation);
    unawaited(_navigation.initialize());
  }

  void _rememberLocation() {
    unawaited(
      _navigation.remember(
        _router.routerDelegate.currentConfiguration.uri.toString(),
      ),
    );
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_rememberLocation);
    _router.dispose();
    if (widget.navigation == null) {
      _navigation.dispose();
      _navigation.auth.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    supportedLocales: appLocales,
    localizationsDelegates: appDelegates,
    locale: switch (context
        .dependOnInheritedWidgetOfExactType<LanguageScope>()
        ?.state
        .language) {
      AppLanguage.ar => const Locale('ar'),
      AppLanguage.en => const Locale('en'),
      _ => null,
    },
    builder: (context, child) => ListenableBuilder(
      listenable: _navigation,
      builder: (context, _) => ReminderLifecycle(
        owner:
            widget.registrationRepository?.readyOwnerId ??
            (_navigation.auth.isAuthenticated && widget.demoAccessEnabled
                ? 'demo'
                : null),
        enabled: widget.registrationRepository == null
            ? widget.demoAccessEnabled
            : (_navigation.preferences?.state.confirmed == true &&
                  _navigation.preferences!.state.settings.notificationsEnabled),
        timeZone: _navigation.preferences?.state.settings.timeZone ?? 'UTC',
        child: FocusLifecycle(
          owner:
              widget.registrationRepository?.readyOwnerId ??
              (_navigation.auth.isAuthenticated && widget.demoAccessEnabled
                  ? 'demo'
                  : null),
          child: RuntimeErrorSurface(child: child!),
        ),
      ),
    ),
    onGenerateTitle: (context) => context.tr('Tarteeb'),
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: widget.themeMode,
    themeAnimationStyle: AnimationStyle.noAnimation,
    restorationScopeId: 'tarteeb',
    routerConfig: _router,
  );
}
