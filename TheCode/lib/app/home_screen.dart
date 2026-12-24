import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/app_strings.dart';
import '../core/widgets/planner_background.dart';
import '../features/personal/application/project_providers.dart';
import '../features/personal/presentation/project_dialog.dart';
import '../features/shared/tasks/presentation/task_navigation.dart';
import '../features/shared/tasks/application/task_providers.dart';
import '../core/theme/app_theme.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_tokens.dart';
import '../core/theme/app_motion.dart';
import '../core/widgets/app_error_banner.dart';
import 'routing/navigation_controller.dart';
import '../features/shared/tasks/domain/task_mode.dart';
import '../features/shared/tasks/presentation/task_feedback_banner.dart';
import '../features/shared/settings/presentation/settings_sync_status.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    required this.shell,
    required this.path,
    required this.navigation,
    super.key,
  });
  final String path;
  final StatefulNavigationShell shell;
  final NavigationController navigation;
  bool get _editing => path.endsWith('/new') || path.endsWith('/edit');

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListenableBuilder(
    listenable: navigation,
    builder: (context, _) => Scaffold(
      body: PlannerBackground(
        child: SafeArea(
          bottom: _editing,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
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
                      semanticsLabel: context.tr("Saving preferences"),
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
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: _editing ? null : const _QuickAdd(),
      bottomNavigationBar: _editing ? null : _PlannerBar(path: path),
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
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: CustomScrollView(
      key: PageStorageKey(mode),
      restorationId: '${mode}Scroll',
      slivers: [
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
    ),
  );
}

class _QuickAdd extends ConsumerWidget {
  const _QuickAdd();
  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final projects = ref.read(projectRepositoryProvider) != null;
    final assignments = ref.read(persistentTasksEnabledProvider);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (label, icon) in [
                ('Add Task', Icons.task_alt_rounded),
                if (projects) ('Add Project', Icons.create_new_folder_rounded),
                if (assignments) ('Add assignment', Icons.school_rounded),
              ])
                ListTile(
                  leading: Icon(icon),
                  title: Text(context.tr(label)),
                  onTap: () => Navigator.pop(sheet, label),
                ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'Add Project') {
      final created = await showProjectDialog(context, ref);
      if (created == true && context.mounted) context.go('/personal/projects');
    } else {
      context.go(
        choice == 'Add Task'
            ? TaskNavigation.create(TaskMode.personal)
            : '/campus/assignments/new',
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(
        color: Theme.of(context).colorScheme.primaryContainer,
        width: 4,
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x596035e9),
          offset: Offset(0, 7),
          blurRadius: 14,
        ),
      ],
    ),
    child: IconButton.filled(
      style: IconButton.styleFrom(
        backgroundColor: AppTheme.action,
        foregroundColor: Colors.white,
        minimumSize: const Size.square(50),
      ),
      tooltip: context.tr('Add'),
      icon: const Icon(Icons.add_rounded, size: 28),
      onPressed: () => _add(context, ref),
    ),
  );
}

class _PlannerBar extends StatelessWidget {
  const _PlannerBar({required this.path});
  final String path;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final index = path.endsWith('/projects')
        ? 3
        : path.contains('/tasks') || path.endsWith('/calendar')
        ? 1
        : path == '/personal' || path == '/campus'
        ? 0
        : 4;
    Widget tab(int i, String name, IconData icon, String location) => Expanded(
      child: Semantics(
        selected: index == i,
        child: IconButton(
          tooltip: context.tr(name),
          icon: Icon(
            icon,
            size: 25,
            shadows: index == i
                ? [
                    Shadow(
                      color: c.primary.withValues(alpha: .35),
                      offset: const Offset(0, 4),
                      blurRadius: 9,
                    ),
                  ]
                : null,
          ),
          color: index == i ? c.primary : c.primary.withValues(alpha: .52),
          onPressed: () => context.go(location),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.primaryContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: SizedBox(
              height: 62,
              child: Row(
                children: [
                  tab(0, 'Home', Icons.home_rounded, '/personal'),
                  tab(
                    1,
                    'Tasks',
                    Icons.calendar_month_rounded,
                    '/personal/tasks',
                  ),
                  const Spacer(),
                  tab(
                    3,
                    'Projects',
                    Icons.description_rounded,
                    '/personal/projects',
                  ),
                  tab(4, 'Tools', Icons.people_alt_rounded, '/personal/tools'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
