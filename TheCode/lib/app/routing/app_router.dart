import '../../core/l10n/app_strings.dart';
import '../../features/personal/presentation/personal_focus_screen.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/shared/summary/domain/productivity_summary.dart';
import '../../features/shared/summary/presentation/summary_screen.dart';

import '../../features/shared/search/domain/content_query.dart';
import '../../features/shared/search/presentation/content_search_screen.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../features/campus/presentation/campus_screen.dart';
import '../../features/campus/presentation/course_resources_screen.dart';
import '../../features/campus/presentation/campus_tasks_screen.dart';
import '../../features/campus/presentation/assignment_editor_screen.dart';
import '../../features/campus/presentation/assignment_list_screen.dart';
import '../../features/campus/presentation/campus_reminders_screen.dart';
import '../../features/campus/domain/assignment_order.dart';
import '../../features/campus/domain/timetable.dart';
import '../../features/campus/domain/schedule_conflicts.dart';
import '../../features/personal/domain/personal_schedule.dart';
import '../../features/campus/presentation/timetable_screen.dart';
import '../../features/campus/presentation/gpa_screen.dart';
import '../../features/campus/presentation/study_slots_screen.dart';
import '../../features/campus/presentation/upcoming_exams_screen.dart';
import '../../features/campus/presentation/study_focus_screen.dart';
import '../../features/personal/presentation/personal_screen.dart';
import '../../features/personal/presentation/eisenhower_screen.dart';
import '../../features/personal/presentation/personal_conflicts.dart';
import '../../features/personal/presentation/personal_goals_screen.dart';
import '../../features/personal/presentation/personal_projects_screen.dart';
import '../../features/personal/presentation/quick_notes_screen.dart';
import '../../features/personal/presentation/personal_routines_screen.dart';
import '../../features/personal/presentation/personal_summary.dart';
import '../../features/personal/application/personal_summary_providers.dart';
import '../../features/personal/presentation/personal_habits_screen.dart';
import '../../features/personal/presentation/personal_tasks_screen.dart';
import '../../features/personal/presentation/personal_planner_screen.dart';
import '../../features/personal/presentation/planner_schedule_dialog.dart';
import '../../features/onboarding/presentation/welcome_screen.dart';
import '../../features/onboarding/presentation/privacy_screen.dart';
import '../../features/onboarding/presentation/mode_selection_screen.dart';
import '../../features/onboarding/presentation/default_mode_screen.dart';
import '../../features/onboarding/application/default_mode_view_model.dart';
import '../../features/onboarding/presentation/dashboard_preview_screen.dart';
import '../../features/onboarding/presentation/account_entry_screen.dart';
import '../../features/shared/password_reset/presentation/password_reset_screen.dart';
import '../../features/shared/settings/presentation/preferences_screen.dart';
import '../../features/shared/account_deletion/presentation/account_deletion.dart';
import '../../features/shared/data_export/presentation/data_export_section.dart';
import '../../features/shared/tasks/domain/task_mode.dart';
import '../../features/shared/calendar/presentation/calendar_screen.dart';
import '../../features/shared/focus/presentation/focus_screen.dart';
import '../../features/shared/tasks/presentation/task_detail_screen.dart';
import '../../features/shared/tasks/presentation/task_editor_screen.dart';
import '../../features/shared/tasks/presentation/task_navigation.dart';
import '../../features/shared/tasks/presentation/task_order_screen.dart';
import '../home_screen.dart';
import 'access_screen.dart';
import 'app_routes.dart';
import 'navigation_controller.dart';

String? navigationRedirect(NavigationController navigation, Uri uri) {
  final requested =
      AppRoutes.destination(uri.toString()) ??
      AppRoutes.destination(uri.queryParameters['from']);
  String gate(String path) => Uri(
    path: path,
    queryParameters: requested == null ? null : {'from': requested},
  ).toString();
  if (!navigation.ready) {
    if (uri.path == AppRoutes.launchPath) return null;
    final next = AppRoutes.publicLocation(uri.toString());
    return Uri(
      path: AppRoutes.launchPath,
      queryParameters: {'from': ?requested, 'next': ?next},
    ).toString();
  }
  if (uri.path == AppRoutes.launchPath) {
    final next = AppRoutes.publicLocation(uri.queryParameters['next']);
    if (next != null) return next;
  }
  // Old preview links must never lead a live account into fictional plans.
  if (navigation.defaultMode != null &&
      !navigation.auth.isAuthenticated &&
      const {
        AppRoutes.privacyPath,
        AppRoutes.chooseModePath,
        AppRoutes.campusPreviewPath,
        AppRoutes.personalPreviewPath,
      }.contains(uri.path)) {
    return gate(AppRoutes.signInPath);
  }
  if (navigation.auth.isAuthenticated &&
      navigation.defaultMode != null &&
      !navigation.defaultMode!.state.ready) {
    final selecting = [
      DefaultModeStatus.choosing,
      DefaultModeStatus.saving,
    ].contains(navigation.defaultMode!.state.status);
    final target = selecting
        ? AppRoutes.chooseModePath
        : gate(AppRoutes.chooseModePath);
    return uri.toString() == target ? null : target;
  }
  if (!navigation.onboarded) {
    return AppRoutes.publicPaths.contains(uri.path)
        ? null
        : gate(AppRoutes.onboardingPath);
  }
  if (!navigation.auth.isAuthenticated) {
    return AppRoutes.publicPaths.contains(uri.path)
        ? null
        : gate(AppRoutes.signInPath);
  }
  if (navigation.preferences != null && !navigation.preferences!.state.ready) {
    final target = gate(AppRoutes.restorePreferencesPath);
    return uri.toString() == target ? null : target;
  }
  if ([
    '/',
    AppRoutes.launchPath,
    AppRoutes.onboardingPath,
    AppRoutes.signInPath,
    AppRoutes.restorePreferencesPath,
    ...AppRoutes.publicPaths,
  ].contains(uri.path)) {
    return navigation.startupLocation(requested);
  }
  return navigation.reconcileStartupLocation(uri.toString());
}

GoRouter createAppRouter({
  required NavigationController navigation,
  required String workspaceLabel,
  required bool demoAccessEnabled,
  String? initialLocation,
}) => GoRouter(
  initialLocation: initialLocation,
  refreshListenable: navigation,
  restorationScopeId: 'router',
  redirect: (context, state) => navigationRedirect(navigation, state.uri),
  routes: [
    GoRoute(
      path: AppRoutes.restorePreferencesPath,
      builder: (context, state) => PreferencesRestoreScreen(
        model: navigation.preferences!,
        onSignOut: navigation.signOut,
      ),
    ),
    GoRoute(
      path: AppRoutes.preferencesPath,
      redirect: (context, state) =>
          navigation.preferences == null ? navigation.lastLocation : null,
      builder: (context, state) => PreferencesScreen(
        accountActions: const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [DataExportSection(), AccountDeletionButton()],
        ),
        key: ValueKey(navigation.preferences!.repository.ownerId),
        model: navigation.preferences!,
        onBack: () => context.go(navigation.lastLocation),
        onSignOut: navigation.signOut,
      ),
    ),
    GoRoute(path: '/', redirect: (context, state) => AppRoutes.launchPath),
    GoRoute(
      name: AppRoutes.launch,
      path: AppRoutes.launchPath,
      builder: (context, state) => AccessScreen(navigation: navigation),
    ),
    GoRoute(
      name: AppRoutes.onboarding,
      path: AppRoutes.onboardingPath,
      builder: (context, state) => WelcomeScreen(
        accountsEnabled: navigation.defaultMode != null,
        onStart: () => context.go(
          AppRoutes.entry(
            AppRoutes.privacyPath,
            from: state.uri.queryParameters['from'],
          ),
        ),
        onRegister: () => context.go(
          AppRoutes.entry(
            AppRoutes.registerPath,
            from: state.uri.queryParameters['from'],
          ),
        ),
        onSignIn: () => context.go(
          AppRoutes.entry(
            AppRoutes.signInPath,
            from: state.uri.queryParameters['from'],
          ),
        ),
      ),
    ),
    GoRoute(
      name: AppRoutes.privacy,
      path: AppRoutes.privacyPath,
      builder: (context, state) => PrivacyScreen(
        onBack: () => context.go(
          AppRoutes.entry(
            AppRoutes.onboardingPath,
            from: state.uri.queryParameters['from'],
          ),
        ),
        onContinue: () => context.go(
          AppRoutes.entry(
            AppRoutes.chooseModePath,
            from: state.uri.queryParameters['from'],
          ),
        ),
      ),
    ),
    GoRoute(
      name: AppRoutes.chooseMode,
      path: AppRoutes.chooseModePath,
      builder: (context, state) =>
          navigation.auth.isAuthenticated && navigation.defaultMode != null
          ? DefaultModeScreen(
              model: navigation.defaultMode!,
              onSignOut: navigation.signOut,
            )
          : ModeSelectionScreen(
              suggestedMode: switch (AppRoutes.destination(
                state.uri.queryParameters['from'],
              )) {
                AppRoutes.campusPath => TaskMode.campus,
                AppRoutes.personalPath => TaskMode.personal,
                _ => null,
              },
              onBack: () => context.go(
                AppRoutes.entry(
                  AppRoutes.privacyPath,
                  from: state.uri.queryParameters['from'],
                ),
              ),
              onSelect: (mode) => context.go(
                mode == TaskMode.campus
                    ? AppRoutes.campusPreviewPath
                    : AppRoutes.personalPreviewPath,
              ),
            ),
    ),
    for (final (name, path, mode, destination) in [
      (
        AppRoutes.campusPreview,
        AppRoutes.campusPreviewPath,
        TaskMode.campus,
        AppRoutes.campusPath,
      ),
      (
        AppRoutes.personalPreview,
        AppRoutes.personalPreviewPath,
        TaskMode.personal,
        AppRoutes.personalPath,
      ),
    ])
      GoRoute(
        name: name,
        path: path,
        builder: (context, state) => ListenableBuilder(
          listenable: navigation,
          builder: (context, _) => DashboardPreviewScreen(
            mode: mode,
            busy: navigation.busy,
            errorMessage: navigation.errorMessage,
            onBack: () => context.go(
              AppRoutes.entry(AppRoutes.chooseModePath, from: destination),
            ),
            onContinue: () async {
              await navigation.completeOnboarding(location: destination);
              if (context.mounted &&
                  navigation.onboarded &&
                  navigation.errorMessage == null) {
                context.go(
                  AppRoutes.entry(AppRoutes.signInPath, from: destination),
                );
              }
            },
          ),
        ),
      ),
    GoRoute(
      name: AppRoutes.resetPassword,
      path: AppRoutes.resetPasswordPath,
      builder: (context, state) => PasswordResetScreen(
        onSignIn: () => context.go(
          AppRoutes.entry(
            AppRoutes.signInPath,
            from: state.uri.queryParameters['from'],
          ),
        ),
      ),
    ),
    for (final (name, path, registration) in [
      (AppRoutes.signIn, AppRoutes.signInPath, false),
      (AppRoutes.register, AppRoutes.registerPath, true),
    ])
      GoRoute(
        name: name,
        path: path,
        builder: (context, state) => ListenableBuilder(
          listenable: navigation,
          builder: (context, _) => AccountEntryScreen(
            registration: registration,
            onResetPassword: () => context.go(
              AppRoutes.entry(
                AppRoutes.resetPasswordPath,
                from: state.uri.queryParameters['from'],
              ),
            ),
            onSignOut: navigation.signOut,
            onSignedIn: () async {
              if (navigation.defaultMode != null) {
                if (context.mounted) {
                  context.go(
                    navigation.onboarded
                        ? (AppRoutes.destination(
                                state.uri.queryParameters['from'],
                              ) ??
                              navigation.lastLocation)
                        : AppRoutes.entry(
                            AppRoutes.chooseModePath,
                            from: state.uri.queryParameters['from'],
                          ),
                  );
                }
                return;
              }
              // Returning users can enter directly on a new device as well.
              if (!navigation.onboarded) await navigation.completeOnboarding();
              if (context.mounted &&
                  navigation.onboarded &&
                  navigation.auth.isAuthenticated) {
                context.go(
                  AppRoutes.destination(state.uri.queryParameters['from']) ??
                      navigation.lastLocation,
                );
              }
            },
            onRegistered: () => context.go(
              navigation.defaultMode != null
                  ? AppRoutes.chooseModePath
                  : navigation.onboarded
                  ? (AppRoutes.destination(state.uri.queryParameters['from']) ??
                        navigation.lastLocation)
                  : AppRoutes.entry(
                      AppRoutes.chooseModePath,
                      from: state.uri.queryParameters['from'],
                    ),
            ),
            demo: demoAccessEnabled,
            busy: navigation.busy,
            errorMessage: navigation.errorMessage,
            onBack: () => context.go(
              AppRoutes.entry(
                AppRoutes.onboardingPath,
                from: state.uri.queryParameters['from'],
              ),
            ),
            onExplore: () => context.go(
              AppRoutes.entry(
                AppRoutes.privacyPath,
                from: state.uri.queryParameters['from'],
              ),
            ),
            onAlternate: () => context.go(
              AppRoutes.entry(
                registration ? AppRoutes.signInPath : AppRoutes.registerPath,
                from: state.uri.queryParameters['from'],
              ),
            ),
            onSignIn: !navigation.auth.canSignIn
                ? null
                : () {
                    if (!navigation.onboarded) {
                      context.go(
                        AppRoutes.entry(
                          AppRoutes.privacyPath,
                          from: state.uri.queryParameters['from'],
                        ),
                      );
                    } else {
                      navigation.signIn();
                    }
                  },
          ),
        ),
      ),
    StatefulShellRoute.indexedStack(
      restorationScopeId: 'modeShell',
      pageBuilder: (context, state, shell) => MaterialPage<void>(
        key: state.pageKey,
        restorationId: 'modeShellPage',
        child: HomeScreen(shell: shell, navigation: navigation),
      ),
      branches: [
        StatefulShellBranch(
          restorationScopeId: 'campusNavigator',
          routes: [
            GoRoute(
              name: AppRoutes.campus,
              path: AppRoutes.campusPath,
              routes: [
                _searchRoute(workspaceLabel, TaskMode.campus),
                _summaryRoute(workspaceLabel, TaskMode.campus),
                _taskOrderRoute(workspaceLabel, TaskMode.campus),
                GoRoute(
                  path: 'study-slots',
                  builder: (context, state) {
                    final course = state.uri.queryParameters['course'];
                    return ModeWorkspace(
                      workspaceLabel: workspaceLabel,
                      mode: 'campus-study-slots',
                      child: StudySlotsScreen(
                        key: ValueKey(course),
                        courseId: course,
                      ),
                    );
                  },
                ),
                GoRoute(
                  path: 'gpa',
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'campus-gpa',
                    child: const GpaScreen(),
                  ),
                ),
                GoRoute(
                  path: 'exams',
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'campus-exams',
                    child: const UpcomingExamsScreen(),
                  ),
                ),
                GoRoute(
                  path: 'reminders',
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'campus-reminders',
                    child: const CampusRemindersScreen(),
                  ),
                ),
                GoRoute(
                  path: 'assignments',
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'campus-assignments',
                    child: AssignmentListScreen(
                      sort: AssignmentSort.parse(
                        state.uri.queryParameters['sort'],
                      ),
                    ),
                  ),
                ),
                GoRoute(
                  path: 'assignments/new',
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'campus-assignment-new',
                    child: const AssignmentEditorScreen(),
                  ),
                ),
                for (final section in [
                  'classes',
                  'upcoming',
                  'deadlines',
                  'courses',
                  'resources',
                  'tasks',
                  'calendar',
                  'focus',
                ])
                  GoRoute(
                    name: 'campus-$section',
                    path: section,
                    builder: (context, state) => ModeWorkspace(
                      workspaceLabel: workspaceLabel,
                      mode: 'campus-$section',
                      child: section == 'tasks'
                          ? const CampusTasksScreen()
                          : section == 'classes'
                          ? TimetableScreen(
                              week: parseTimetableWeek(
                                state.uri.queryParameters['week'],
                              ),
                            )
                          : section == 'calendar'
                          ? CalendarScreen(
                              mode: TaskMode.campus,
                              busyEntries: (records, start, end) =>
                                  CampusSchedule(records).between(start, end),
                            )
                          : section == 'focus'
                          ? switch (state.uri.queryParameters['study']) {
                              final String id => StudyFocusScreen(id: id),
                              null => const FocusScreen(mode: TaskMode.campus),
                            }
                          : CampusScreen(section: section),
                    ),
                    routes: section == 'courses'
                        ? [
                            GoRoute(
                              name: 'campus-course',
                              path: ':courseId',
                              routes: [
                                GoRoute(
                                  path: 'assignments/new',
                                  builder: (context, state) => ModeWorkspace(
                                    workspaceLabel: workspaceLabel,
                                    mode: 'campus-course-assignment-new',
                                    child: AssignmentEditorScreen(
                                      courseId:
                                          state.pathParameters['courseId'],
                                    ),
                                  ),
                                ),
                              ],
                              builder: (context, state) => ModeWorkspace(
                                workspaceLabel: workspaceLabel,
                                mode:
                                    'course-${state.pathParameters['courseId']}',
                                child: CampusScreen(
                                  section: 'course',
                                  courseId: state.pathParameters['courseId'],
                                ),
                              ),
                            ),
                          ]
                        : section == 'resources'
                        ? [
                            GoRoute(
                              path: ':courseId',
                              builder: (context, state) => ModeWorkspace(
                                workspaceLabel: workspaceLabel,
                                mode: 'campus-course-resources',
                                child: CourseResourcesScreen(
                                  courseId: state.pathParameters['courseId'],
                                ),
                              ),
                            ),
                          ]
                        : section == 'tasks'
                        ? _taskRoutes(workspaceLabel, TaskMode.campus)
                        : [],
                  ),
              ],
              builder: (context, state) => ModeWorkspace(
                workspaceLabel: workspaceLabel,
                mode: 'campus',
                child: const CampusScreen(),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          restorationScopeId: 'personalNavigator',
          routes: [
            GoRoute(
              name: AppRoutes.personal,
              path: AppRoutes.personalPath,
              routes: [
                _searchRoute(workspaceLabel, TaskMode.personal),
                _summaryRoute(workspaceLabel, TaskMode.personal),
                GoRoute(
                  path: 'focus',
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'personal-focus',
                    child: PersonalFocusScreen(
                      initialTaskId: state.uri.queryParameters['task'],
                    ),
                  ),
                ),
                GoRoute(
                  path: 'calendar',
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'personal-calendar',
                    child: CalendarScreen(
                      mode: TaskMode.personal,
                      busyEntries: (records, start, end) =>
                          PersonalSchedule.fromRecords(records)
                              .occupied(start, end),
                      periodSummary: PersonalCalendarConflicts.new,
                      periodAction: (page, select) => AddTimeBlockButton(
                        date: page.selection.date,
                        zone: page.timeZone,
                        onCreated: select,
                      ),
                    ),
                  ),
                ),
                GoRoute(
                  name: AppRoutes.personalTasks,
                  path: 'tasks',
                  routes: _taskRoutes(workspaceLabel, TaskMode.personal),
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'personal-tasks',
                    child: const PersonalTasksScreen(),
                  ),
                ),
                _taskOrderRoute(workspaceLabel, TaskMode.personal),
                GoRoute(
                  path: 'eisenhower',
                  builder: (_, _) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'personal-eisenhower',
                    child: const EisenhowerScreen(),
                  ),
                ),
                GoRoute(
                  path: 'routines',
                  builder: (_, _) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'personal-routines',
                    child: const PersonalRoutinesScreen(),
                  ),
                ),
                GoRoute(
                  path: 'notes',
                  builder: (_, state) {
                    final taskId = state.uri.queryParameters['task'];
                    return ModeWorkspace(
                      workspaceLabel: workspaceLabel,
                      mode: 'personal-notes-${taskId ?? 'all'}',
                      child: QuickNotesScreen(taskId: taskId),
                    );
                  },
                ),
                GoRoute(
                  path: 'projects',
                  builder: (_, _) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'personal-projects',
                    child: const PersonalProjectsScreen(),
                  ),
                ),
                GoRoute(
                  path: 'goals',
                  builder: (_, _) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'personal-goals',
                    child: const PersonalGoalsScreen(),
                  ),
                ),
                GoRoute(
                  path: 'habits',
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'personal-habits',
                    child: const PersonalHabitsScreen(),
                  ),
                ),
                GoRoute(
                  path: 'upcoming',
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'personal-upcoming',
                    child: const PersonalPlannerScreen(section: 'upcoming'),
                  ),
                ),
                GoRoute(
                  name: AppRoutes.personalPlanner,
                  path: 'planner',
                  builder: (context, state) => ModeWorkspace(
                    workspaceLabel: workspaceLabel,
                    mode: 'personal-planner',
                    child: const PersonalPlannerScreen(),
                  ),
                ),
              ],
              builder: (context, state) => ModeWorkspace(
                workspaceLabel: workspaceLabel,
                mode: 'personal',
                child: const PersonalScreen(),
              ),
            ),
          ],
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          child: AppEmptyState(
            title: context.tr("Page not found"),
            message: context.tr("This link is not available."),
            actionLabel: context.tr("Go to home"),
            onAction: () => context.go('/'),
          ),
        ),
      ),
    ),
  ),
);

GoRoute _taskOrderRoute(String workspaceLabel, TaskMode mode) => GoRoute(
  path: TaskNavigation.orderSegment(mode),
  builder: (_, _) => ModeWorkspace(
    workspaceLabel: workspaceLabel,
    mode: '${mode.name}-${TaskNavigation.orderSegment(mode)}',
    child: TaskOrderScreen(mode: mode),
  ),
);

GoRoute _summaryRoute(String workspaceLabel, TaskMode mode) => GoRoute(
  path: 'summary',
  builder: (context, state) => ModeWorkspace(
    workspaceLabel: workspaceLabel,
    mode: '${mode.name}-summary',
    child: SummaryScreen(
      mode: mode,
      habitSection: mode == TaskMode.personal
          ? HabitPerformanceSection.new
          : null,
      refreshHabits: mode == TaskMode.personal ? refreshHabitPerformance : null,
      range: SummaryRange.parse(state.uri.queryParameters),
    ),
  ),
);

GoRoute _searchRoute(String workspaceLabel, TaskMode mode) => GoRoute(
  path: 'search',
  builder: (context, state) => ModeWorkspace(
    workspaceLabel: workspaceLabel,
    mode: '${mode.name}-search',
    child: ContentSearchScreen(
      workspace: mode,
      query: ContentQuery.parse(state.uri.queryParameters, mode),
    ),
  ),
);

List<RouteBase> _taskRoutes(String workspaceLabel, TaskMode mode) => [
  GoRoute(
    name: '${mode.name}-task-new',
    path: 'new',
    builder: (context, state) => ModeWorkspace(
      workspaceLabel: workspaceLabel,
      mode: '${mode.name}-task-new',
      child: TaskEditorScreen(mode: mode),
    ),
  ),
  GoRoute(
    name: '${mode.name}-task-detail',
    path: ':taskId',
    builder: (context, state) => ModeWorkspace(
      workspaceLabel: workspaceLabel,
      mode: '${mode.name}-task-${state.pathParameters['taskId']}',
      child: TaskDetailScreen(
        key: ValueKey((mode, state.pathParameters['taskId'])),
        mode: mode,
        noteControl: mode == TaskMode.personal
            ? (task, enabled) =>
                  QuickNotesButton(taskId: task.id, enabled: enabled)
            : null,
        projectControl: mode == TaskMode.personal
            ? (task, enabled) =>
                  TaskProjectControl(task: task, enabled: enabled)
            : null,
        taskId: state.pathParameters['taskId']!,
      ),
    ),
    routes: [
      GoRoute(
        name: '${mode.name}-task-edit',
        path: 'edit',
        builder: (context, state) => ModeWorkspace(
          workspaceLabel: workspaceLabel,
          mode: '${mode.name}-task-${state.pathParameters['taskId']}-edit',
          child: TaskEditorScreen(
            mode: mode,
            taskId: state.pathParameters['taskId']!,
          ),
        ),
      ),
    ],
  ),
];
