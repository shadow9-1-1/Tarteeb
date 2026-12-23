import '../features/shared/focus/application/focus_session_records.dart';
import '../features/campus/application/study_focus.dart';
import '../features/campus/presentation/schedule_warnings.dart';
import '../features/personal/presentation/personal_schedule_warning.dart';
import '../features/shared/tasks/presentation/task_editor_screen.dart';
import '../features/personal/application/personal_focus_providers.dart';
import '../features/shared/focus/data/preferences_focus_session_repository.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/personal/application/goal_providers.dart';
import '../features/personal/application/project_providers.dart';
import '../features/personal/application/quick_note_providers.dart';
import '../features/personal/application/routine_providers.dart';
import '../features/personal/data/in_memory_personal_repository.dart';
import '../features/personal/application/habit_providers.dart';
import '../features/personal/application/time_block_providers.dart';
import '../features/personal/application/habit_completion_providers.dart';
import '../features/personal/data/in_memory_habit_repository.dart';
import '../features/personal/data/in_memory_habit_completion_repository.dart';

import '../core/firebase/firebase_clients.dart';
import '../core/diagnostics/app_diagnostics.dart';
import '../core/diagnostics/runtime_error_boundary.dart';
import '../core/domain/repository_failure.dart';
import '../core/state/app_clock.dart';
import '../features/shared/holidays/application/holiday_providers.dart';
import '../features/shared/holidays/data/nager_holiday_service.dart';
import '../features/shared/focus/application/focus_timer_view_model.dart';
import '../features/shared/focus/data/preferences_focus_timer_repository.dart';
import '../features/onboarding/application/default_mode_view_model.dart';
import '../features/onboarding/data/firebase_default_mode_repository.dart';
import '../features/shared/password_reset/application/password_reset_view_model.dart';
import '../features/shared/password_reset/data/firebase_password_reset_repository.dart';
import '../features/shared/registration/application/registration_view_model.dart';
import '../features/shared/registration/data/account_registration_repository.dart';
import '../features/shared/registration/data/firebase_registration_backend.dart';
import '../features/shared/planning/application/planning_providers.dart';
import 'planning_composition.dart';
import '../features/campus/application/course_file_view_model.dart';
import '../features/campus/application/schedule_import_view_model.dart';
import '../features/campus/data/device_course_file_picker.dart';
import '../features/shared/summary/application/summary_view_model.dart';
import '../features/shared/search/application/content_search_view_model.dart';
import '../features/shared/dashboard/application/dashboard_view_model.dart';
import '../features/shared/calendar/application/calendar_view_model.dart';
import '../features/shared/reminders/application/reminder_controller.dart';
import '../features/shared/reminders/data/preferences_reminder_repository.dart';
import '../features/shared/reminders/data/plugin_device_notifications.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/app_tokens.dart';
import '../features/campus/application/campus_providers.dart';
import '../features/campus/domain/campus_data.dart';
import '../features/personal/application/personal_providers.dart';
import '../features/personal/domain/personal_data.dart';
import '../features/shared/tasks/application/task_providers.dart';
import '../features/shared/tasks/data/in_memory_task_repository.dart';
import '../features/shared/settings/application/settings_providers.dart';
import '../features/shared/settings/application/language_view_model.dart';
import '../features/shared/settings/data/preferences_language_repository.dart';
import '../features/shared/settings/presentation/language_menu.dart';
import '../core/l10n/app_strings.dart';
import '../features/shared/account_deletion/application/account_deletion_view_model.dart';
import '../features/shared/account_deletion/data/firebase_account_deletion_repository.dart';
import '../features/shared/data_export/application/data_export_view_model.dart';
import '../features/shared/data_export/data/save_export.dart';
import '../features/shared/settings/application/account_settings_view_model.dart';
import '../features/shared/settings/data/firebase_account_settings_repository.dart';
import '../features/shared/settings/data/preferences_account_settings_cache.dart';
import '../features/shared/settings/data/preferences_settings_repository.dart';
import '../features/shared/settings/domain/app_settings.dart';
import '../features/shared/settings/domain/settings_repository.dart';
import 'config/app_config.dart';
import 'config/firebase_config.dart';
import 'demo_tasks.dart';
import 'firebase_bootstrap.dart';
import 'routing/navigation_controller.dart';
import 'tarteeb_app.dart';

/// The composition root selects infrastructure. Features only see contracts.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  installRuntimeErrorHandlers();
  try {
    final config = AppConfig.parse(
      environment: const String.fromEnvironment('APP_ENV'),
      flavor: appFlavor,
    );
    final firebaseConfig =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? await FirebaseConfig.forAndroid(
            config,
            release: kReleaseMode,
            readProductionOptions: () =>
                const OptionalMethodChannel('tarteeb/client-config')
                    .invokeMethod<String>('productionOptions'),
          )
        : FirebaseConfig.fromEnvironment(config);
    final firebase = await initializeFirebase(firebaseConfig)
        .timeout(const Duration(seconds: 20));
    runApp(createApp(config, firebase: firebase));
  } catch (error) {
    AppDiagnostics.record(
      DiagnosticEvent.startup,
      failure: RepositoryFailure.from(error).kind,
    );
    runApp(
      ConfigurationErrorApp(configurationFailure: error is FormatException),
    );
  }
}

/// Firebase builds use real registration and private profiles, without demo data.
Widget createApp(
  AppConfig config, {
  NavigationController? navigation,
  FirebaseClients? firebase,
  SettingsRepository? settings,
  DateTime Function()? dashboardClock,
}) => ProviderScope(
  overrides: [
    holidayServiceProvider.overrideWith(
      (ref) => NagerHolidayService(clock: ref.watch(appClockProvider)),
    ),
    if (firebase == null)
      routineRepositoryProvider.overrideWith((ref) {
        ref.watch(taskRepositoryProvider);
        return InMemoryRoutineRepository('demo');
      }),
    if (firebase == null)
      quickNoteRepositoryProvider.overrideWith(
        (ref) => InMemoryQuickNoteRepository(
          'demo',
          ref.watch(taskRepositoryProvider),
          ref.watch(appClockProvider),
        ),
      ),
    if (firebase == null)
      projectRepositoryProvider.overrideWith((ref) {
        ref.watch(taskRepositoryProvider);
        return InMemoryProjectRepository('demo');
      }),
    if (firebase == null)
      goalRepositoryProvider.overrideWith((ref) {
        ref.watch(taskRepositoryProvider);
        return InMemoryGoalRepository('demo');
      }),
    if (firebase == null)
      timeBlockRepositoryProvider.overrideWith(composeDemoBlocks),
    if (firebase == null)
      personalHabitRepositoryProvider.overrideWith(
        (ref) => InMemoryHabitRepository('demo'),
      ),
    if (dashboardClock != null)
      dashboardClockProvider.overrideWithValue(dashboardClock),
    settingsRepositoryProvider.overrideWith(
      (ref) =>
          settings ??
          PreferencesSettingsRepository(namespace: config.environment.name),
    ),
    if (firebase != null) firebaseClientsProvider.overrideWithValue(firebase),
    if (firebase != null) ...[
      if (config.environment == AppEnvironment.development)
        courseFileRepositoryProvider.overrideWith(composeCourseFileRepository),
      scheduleImportRepositoryProvider.overrideWith(
        composeScheduleImportRepository,
      ),
      if (config.environment == AppEnvironment.development)
        courseFilePickerProvider.overrideWithValue(
          const DeviceCourseFilePicker(),
        ),
    ],
    languageRepositoryProvider.overrideWith(
      (ref) => PreferencesLanguageRepository(
        firebase?.app.name ?? config.environment.name,
      ),
    ),
    if (firebase != null)
      dataExportRepositoryProvider.overrideWith(composeDataExportRepository),
    if (firebase != null) saveExportProvider.overrideWithValue(saveExport),
    if (firebase != null)
      accountDeletionRepositoryProvider.overrideWith(
        (ref) => FirebaseAccountDeletionRepository(
          auth: firebase.auth,
          firestore: firebase.firestore,
          accounts: ref.watch(registrationRepositoryProvider)!,
        ),
      ),
    if (firebase != null)
      accountSettingsCacheProvider.overrideWith(
        (ref) => PreferencesAccountSettingsCache(namespace: firebase.app.name),
      ),
    if (firebase != null)
      accountSettingsRepositoryProvider.overrideWith(
        (ref) => FirebaseAccountSettingsRepository(
          auth: firebase.auth,
          firestore: firebase.firestore,
          accounts: ref.watch(registrationRepositoryProvider)!,
        ),
      ),
    if (firebase != null)
      defaultModeRepositoryProvider.overrideWith(
        (ref) => FirebaseDefaultModeRepository(
          auth: firebase.auth,
          firestore: firebase.firestore,
          accounts: ref.watch(registrationRepositoryProvider)!,
        ),
      ),
    if (firebase != null)
      passwordResetRepositoryProvider.overrideWith(
        (ref) => FirebasePasswordResetRepository(firebase.auth),
      ),
    if (firebase != null)
      registrationRepositoryProvider.overrideWith((ref) {
        final repository = AccountRegistrationRepository(
          FirebaseRegistrationBackend(
            auth: firebase.auth,
            firestore: firebase.firestore,
          ),
        );
        ref.onDispose(repository.dispose);
        return repository;
      }),
    if (firebase != null)
      planningRepositoriesProvider.overrideWith(composePlanningRepositories),
    habitCompletionRepositoryProvider.overrideWith(
      firebase != null
          ? composeHabitCompletionRepository
          : (ref) => InMemoryHabitCompletionRepository(
              ref.watch(personalHabitRepositoryProvider),
            ),
    ),
    if (firebase != null)
      persistentTasksEnabledProvider.overrideWithValue(true),
    personalTaskScheduleCheckProvider.overrideWithValue(confirmPersonalTask),
    taskScheduleCheckProvider.overrideWithValue(
      firebase == null ? confirmDemoCampusTask : confirmCampusTask,
    ),
    if (firebase != null) liveDashboardEnabledProvider.overrideWithValue(true),
    if (firebase != null)
      dashboardRepositoryProvider.overrideWith(composeDashboardRepository),
    calendarRepositoryProvider.overrideWith(composeCalendarRepository),
    productivitySummaryRepositoryProvider.overrideWith(
      composeSummaryRepository,
    ),
    contentSearchRepositoryProvider.overrideWith(
      composeContentSearchRepository,
    ),
    if (firebase == null)
      focusSessionRepositoryProvider.overrideWith(
        (ref) => PreferencesFocusSessionRepository(
          ownerId: 'demo',
          namespace: config.environment.name,
        ),
      ),
    focusTimerViewModelProvider.overrideWith((ref) {
      final model = FocusTimerViewModel(
        PreferencesFocusTimerRepository(namespace: config.environment.name),
        // Only a controlled app clock replaces the live timer's stopwatch.
        clock: dashboardClock,
        linkTask: (owner, id) =>
            ref.read(personalFocusActionsProvider).link(owner, id),
        linkStudy: (owner, id) => resolveStudyFocus(
          ref.read(planningRepositoriesProvider),
          owner,
          id,
        ),
        saveSession: (timer) =>
            ref.read(focusSessionRecorderProvider).save(timer),
      );
      ref.onDispose(model.dispose);
      return model;
    }),
    reminderControllerProvider.overrideWith((ref) {
      final controller = ReminderController(
        PreferencesReminderRepository(namespace: config.environment.name),
        PluginDeviceNotifications(),
      );
      ref.onDispose(controller.dispose);
      return controller;
    }),
    personalSourceProvider.overrideWithValue(
      () async => config.useDemoData && firebase == null
          ? samplePersonal
          : const PersonalData(),
    ),
    campusSourceProvider.overrideWithValue(
      () async => config.useDemoData && firebase == null
          ? sampleCampus
          : const CampusData(),
    ),
    taskRepositoryProvider.overrideWith(
      firebase != null
          ? composePersistentTaskRepository
          : (ref) =>
                InMemoryTaskRepository(config.useDemoData ? demoTasks : []),
    ),
  ],
  child: _ConfiguredApp(config: config, navigation: navigation),
);

class _ConfiguredApp extends ConsumerWidget {
  const _ConfiguredApp({required this.config, this.navigation});
  final AppConfig config;
  final NavigationController? navigation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(accountSettingsViewModelProvider);
    ref.watch(accountSettingsStateProvider);
    final theme = preferences == null
        ? ref.watch(themePreferenceProvider).asData?.value
        : preferences.state.settings.theme;
    final language = ref.watch(languageViewModelProvider);
    final app = TarteebApp(
      workspaceLabel: ref.watch(registrationRepositoryProvider) != null
          ? 'Your private workspace'
          : config.workspaceLabel,
      demoAccessEnabled:
          config.useDemoData &&
          ref.watch(registrationRepositoryProvider) == null,
      registrationRepository: ref.watch(registrationRepositoryProvider),
      defaultModeRepository: ref.watch(defaultModeRepositoryProvider),
      accountPreferences: preferences,
      navigation: navigation,
      preferenceNamespace: config.environment.name,
      settingsRepository: ref.watch(settingsRepositoryProvider),
      themeMode: switch (theme) {
        ThemePreference.light => ThemeMode.light,
        ThemePreference.dark => ThemeMode.dark,
        _ => ThemeMode.system,
      },
    );
    return StreamBuilder<LanguageState>(
      stream: language.changes,
      builder: (context, _) =>
          LanguageScope(model: language, state: language.state, child: app),
    );
  }
}

class ConfigurationErrorApp extends StatelessWidget {
  const ConfigurationErrorApp({this.configurationFailure = true, super.key});
  final bool configurationFailure;

  @override
  Widget build(BuildContext context) => MaterialApp(
    supportedLocales: appLocales,
    localizationsDelegates: appDelegates,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: ThemeMode.system,
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.page),
            child: Builder(
              builder: (context) => Text(
                context.tr(
                  configurationFailure
                      ? 'This build is not configured correctly. Please contact the app team.'
                      : 'The app could not start. Check your connection and restart the app. If the problem continues, contact support.',
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
