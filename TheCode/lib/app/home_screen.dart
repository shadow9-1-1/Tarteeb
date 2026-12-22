import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/app_strings.dart';
import '../features/shared/dashboard/application/dashboard_view_model.dart';
import '../features/campus/application/timetable_providers.dart';
import '../features/campus/application/upcoming_exam_providers.dart';
import '../features/shared/calendar/application/calendar_view_model.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_tokens.dart';
import '../core/theme/app_motion.dart';
import '../core/widgets/app_error_banner.dart';
import 'routing/navigation_controller.dart';
import 'routing/app_routes.dart';
import '../features/shared/tasks/domain/task_mode.dart';
import '../features/shared/tasks/presentation/task_feedback_banner.dart';
import '../features/shared/settings/presentation/mode_navigation_bar.dart';
import '../features/shared/settings/presentation/language_menu.dart';
import '../features/shared/settings/presentation/settings_sync_status.dart';

/// Two mode branches keep independent navigation and scroll state.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({required this.shell, required this.navigation, super.key});
  final StatefulNavigationShell shell;
  final NavigationController navigation;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListenableBuilder(
    listenable: navigation,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(context.tr("Tarteeb")),
        ),
        actions: [
          const LanguageMenu(),
          IconButton(
            tooltip: context.tr("Summary"),
            icon: const Icon(Icons.insights_outlined),
            onPressed: () => context.go(
              '/${shell.currentIndex == 0 ? 'campus' : 'personal'}/summary',
            ),
          ),
          if (navigation.preferences != null)
            IconButton(
              tooltip: context.tr("Preferences"),
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => context.go(AppRoutes.preferencesPath),
            ),
          IconButton(
            tooltip: context.tr("Sign out"),
            icon: const Icon(Icons.logout),
            onPressed: navigation.busy ? null : navigation.signOut,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (navigation.preferences case final preferences?
                when preferences.state.fromCache ||
                    preferences.state.cacheWriteFailed)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .3,
                ),
                child: SingleChildScrollView(
                  child: SettingsSyncStatus(model: preferences),
                ),
              ),
            if (navigation.preferences?.state.saving == true)
              LinearProgressIndicator(
                semanticsLabel: context.tr("Saving mode"),
              ),
            if (navigation.preferences?.state.message != null)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: AppErrorBanner(
                  message: navigation.preferences!.state.message!,
                ),
              ),
            if (navigation.errorMessage != null)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: AppErrorBanner(message: navigation.errorMessage!),
              ),
            Expanded(
              child: AppFadeIn(
                trigger: shell.currentIndex,
                duration: AppMotion.navigation,
                animateOnMount: false,
                child: shell,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ModeNavigationBar(
        selected: shell.currentIndex == 0 ? TaskMode.campus : TaskMode.personal,
        onSelected: !navigation.canSelectMode
            ? null
            : (mode) async {
                final index = mode == TaskMode.campus ? 0 : 1;
                final saved = await navigation.selectMode(mode);
                if (context.mounted && saved) {
                  ref.invalidate(
                    calendarRecordsProvider(
                      index == 0 ? TaskMode.campus : TaskMode.personal,
                    ),
                  );
                  if (ref.read(liveDashboardEnabledProvider)) {
                    if (index == 0) {
                      ref.invalidate(timetableRecordsProvider);
                      ref.invalidate(examRecordsProvider);
                    }
                    ref.invalidate(
                      dashboardRecordsProvider(
                        index == 0 ? TaskMode.campus : TaskMode.personal,
                      ),
                    );
                  }
                  shell.goBranch(
                    index,
                    initialLocation: index == shell.currentIndex,
                  );
                }
              },
      ),
    ),
  );
}

class ModeWorkspace extends StatelessWidget {
  const ModeWorkspace({
    required this.workspaceLabel,
    required this.mode,
    required this.child,
    super.key,
  });
  final String workspaceLabel;
  final String mode;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    key: PageStorageKey(mode),
    restorationId: '${mode}Scroll',
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.sm,
            AppSpacing.page,
            AppSpacing.md,
          ),
          child: Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.tr(workspaceLabel),
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              Tooltip(
                message: context.tr("Calendar"),
                child: TextButton.icon(
                  onPressed: () => context.go(
                    '/${mode.startsWith('personal') ? 'personal' : 'campus'}/calendar',
                  ),
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(context.tr("Calendar")),
                ),
              ),
              TextButton.icon(
                onPressed: () => context.go(
                  '/${mode.startsWith('personal') ? 'personal' : 'campus'}/search',
                ),
                icon: const Icon(Icons.search),
                label: Text(context.tr("Search")),
              ),
              TextButton.icon(
                onPressed: () => context.go(
                  '/${mode.startsWith('personal') ? 'personal' : 'campus'}/focus',
                ),
                icon: const Icon(Icons.timer_outlined),
                label: Text(context.tr("Focus timer")),
              ),
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: TaskFeedbackBanner(
            mode: mode.startsWith('personal')
                ? TaskMode.personal
                : TaskMode.campus,
          ),
        ),
      ),
      child,
    ],
  );
}
