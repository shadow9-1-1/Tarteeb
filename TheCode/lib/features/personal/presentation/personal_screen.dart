import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_loader.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_navigation.dart';
import '../application/personal_providers.dart';
import '../application/time_block_providers.dart';
import '../domain/personal_planner.dart';
import 'personal_conflicts.dart';
import 'eisenhower_screen.dart';
import 'personal_day_screen.dart';
import 'personal_goals_screen.dart';
import 'personal_projects_screen.dart';
import 'personal_routines_screen.dart';
import 'personal_summary.dart';
import 'quick_notes_screen.dart';
import '../../shared/tasks/presentation/task_order_screen.dart';
import 'personal_widgets.dart';

class PersonalScreen extends ConsumerWidget {
  const PersonalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(liveDashboardEnabledProvider)) {
      return const PersonalDayScreen();
    }
    final tasks = ref.watch(tasksProvider(TaskMode.personal));
    final progress = ref.watch(personalTaskProgressProvider);
    final data = ref.watch(personalDataProvider);
    return SliverToBoxAdapter(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.page),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    context.tr("Your personal day"),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(context.tr(data.asData?.value.dayLabel ?? 'Today')),
                const SizedBox(height: AppSpacing.sm),
                Text(context.tr("A little structure. More room for you.")),
                const SizedBox(height: AppSpacing.lg),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    FilledButton.icon(
                      onPressed: () => context.go('/personal/tasks'),
                      icon: const Icon(Icons.checklist),
                      label: Text(context.tr("Personal tasks")),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/personal/planner'),
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(context.tr("Open planner")),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/personal/habits'),
                      icon: const Icon(Icons.repeat),
                      label: Text(context.tr("Habits")),
                    ),
                    const GoalsButton(),
                    const ProjectsButton(),
                    const RoutinesButton(),
                    const QuickNotesButton(),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                const _TodayBlocks(),
                const SuggestedOrderPreview(),
                const EisenhowerPreview(),
                const PersonalSummaryPreview(),
                const QuickNotePreview(),
                const GoalPreview(),
                const ProjectPreview(),
                const RoutinePreview(),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide =
                        constraints.maxWidth >= 800 &&
                        MediaQuery.textScalerOf(context).scale(16) <= 24;
                    final taskColumn = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        tasks.when(
                          skipLoadingOnRefresh: false,
                          loading: () =>
                              AppLoader(label: context.tr("Loading tasks")),
                          error: (error, _) => RepositoryError(
                            error: error,
                            fallback: context.tr(
                              "Tasks could not be loaded. Please try again.",
                            ),
                            retryLabel: context.tr("Retry tasks"),
                            onRetry: () => ref.invalidate(
                              tasksProvider(TaskMode.personal),
                            ),
                          ),
                          data: (items) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              PersonalProgressCard(
                                completed: items
                                    .where((task) => task.isCompleted)
                                    .length,
                                total: items.length,
                                progress: progress.asData?.value ?? 0,
                                onTasks: () => context.go('/personal/tasks'),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              _TodayTasks(tasks: items),
                            ],
                          ),
                        ),
                      ],
                    );
                    final wellbeingColumn = data.when(
                      skipLoadingOnRefresh: false,
                      loading: () => AppLoader(
                        label: context.tr("Loading your personal day"),
                      ),
                      error: (error, _) => RepositoryError(
                        error: error,
                        fallback: context.tr(
                          "Your personal day could not be loaded. Please try again.",
                        ),
                        retryLabel: context.tr("Retry"),
                        onRetry: () => ref.invalidate(personalDataProvider),
                      ),
                      data: (day) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          PersonalFocusCard(
                            data: day,
                            onPlanner: () => context.go('/personal/planner'),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          PersonalHabitsCard(data: day),
                        ],
                      ),
                    );
                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: taskColumn),
                          const SizedBox(width: AppSpacing.lg),
                          Expanded(flex: 2, child: wellbeingColumn),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        taskColumn,
                        const SizedBox(height: AppSpacing.lg),
                        wellbeingColumn,
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  context.tr(
                    "Mock tasks, goals and time blocks stay until restart. Habits and focus are sample previews.",
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TodayTasks extends StatelessWidget {
  const _TodayTasks({required this.tasks});
  final List<Task> tasks;

  @override
  Widget build(BuildContext context) => PersonalCard(
    title: context.tr("Today’s tasks"),
    icon: Icons.today_outlined,
    children: [
      if (tasks.isEmpty)
        AppEmptyState(
          message: context.tr("No tasks yet. Your plans will appear here."),
        ),
      for (final task in tasks.take(4))
        ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          leading: Icon(
            task.isCompleted ? Icons.check_circle : Icons.circle_outlined,
            semanticLabel: task.isCompleted
                ? context.tr("Completed")
                : context.tr("To do"),
          ),
          title: Text(task.title, style: Theme.of(context).textTheme.bodyLarge),
          subtitle: Text(context.tr(task.status.label)),
          onTap: () =>
              context.go(TaskNavigation.detail(TaskMode.personal, task.id)),
        ),
      if (tasks.length > 4)
        Text(context.tr("+{0} more in Personal tasks", [tasks.length - 4])),
    ],
  );
}

class _TodayBlocks extends ConsumerWidget {
  const _TodayBlocks();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(personalEventsProvider).asData?.value;
    final tasks = ref.watch(tasksProvider(TaskMode.personal)).asData?.value;
    if (events == null || tasks == null) return const SizedBox.shrink();
    final now =
        ref.watch(appNowProvider).asData?.value ?? ref.read(appClockProvider)();
    final day = PersonalPlanner.compute(
      tasks,
      CalendarSelection(now.toUtc(), view: CalendarView.day),
      'UTC',
      blocks: events.blocks,
      habits: events.habits,
    ).days.single;
    final today = day.entries.whereType<PlannedBlock>();
    if (today.isEmpty && day.conflicts.isEmpty) return const SizedBox.shrink();
    String at(DateTime instant) =>
        instant.toIso8601String().substring(0, 16).replaceFirst('T', ' ');
    return PersonalCard(
      title: context.tr("Today’s time blocks (UTC)"),
      icon: Icons.schedule,
      children: [
        PersonalConflictPanel(conflicts: day.conflicts, zone: 'UTC'),
        for (final entry in today) ...[
          Text(
            entry.block.title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text('${at(entry.start)} – ${at(entry.end)}'),
        ],
      ],
    );
  }
}
