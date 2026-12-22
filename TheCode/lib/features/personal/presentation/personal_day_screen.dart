import '../application/habit_completion_providers.dart';
import 'habit_progress_control.dart';
import 'personal_goals_screen.dart';
import 'personal_projects_screen.dart';
import 'personal_routines_screen.dart';
import 'personal_summary.dart';
import 'quick_notes_screen.dart';
import '../../shared/tasks/presentation/task_order_screen.dart';
import '../application/quick_note_providers.dart';
import '../application/routine_providers.dart';
import '../application/project_providers.dart';
import '../application/goal_providers.dart';
import 'personal_conflicts.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/dashboard/domain/dashboard.dart';
import '../../shared/dashboard/presentation/mode_dashboard_screen.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_deadline.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_navigation.dart';
import '../application/personal_day_provider.dart';
import '../domain/personal_day.dart';

/// FR-P01: a whole daily view, independent of the seven-day upcoming preview.
class PersonalDayScreen extends ConsumerStatefulWidget {
  const PersonalDayScreen({super.key});
  @override
  ConsumerState<PersonalDayScreen> createState() => _PersonalDayScreenState();
}

class _PersonalDayScreenState extends ConsumerState<PersonalDayScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _refresh() {
    refreshDashboard(ref, TaskMode.personal);
    ref.invalidate(habitCompletionsProvider);
    ref.invalidate(personalGoalsProvider);
    ref.invalidate(personalProjectsProvider);
    ref.invalidate(personalRoutinesProvider);
    ref.invalidate(quickNotesProvider);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      sectionBox(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 24),
            _heading(context, 'Your personal day'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => context.go('/personal/tasks'),
                  icon: const Icon(Icons.checklist),
                  label: const Text('Personal tasks'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.go('/personal/tasks/new'),
                  icon: const Icon(Icons.add),
                  label: const Text('Add task'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.go('/personal/planner'),
                  icon: const Icon(Icons.view_week_outlined),
                  label: const Text('Open planner'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.go('/personal/focus'),
                  icon: const Icon(Icons.timer_outlined),
                  label: const Text('Focus on a task'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.go('/personal/habits'),
                  icon: const Icon(Icons.repeat),
                  label: const Text('Habits'),
                ),
                const GoalsButton(),
                const ProjectsButton(),
                const RoutinesButton(),
                const QuickNotesButton(),
                OutlinedButton.icon(
                  onPressed: () => context.go('/personal/calendar'),
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: const Text('Calendar'),
                ),
                OutlinedButton(
                  onPressed: () => context.go('/personal/upcoming'),
                  child: const Text('Upcoming activity'),
                ),
                OutlinedButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh'),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
      sectionBox(const SuggestedOrderPreview()),
      sectionBox(const PersonalSummaryPreview()),
      sectionBox(const QuickNotePreview()),
      sectionBox(const GoalPreview()),
      sectionBox(const ProjectPreview()),
      sectionBox(const RoutinePreview()),
      RepositoryStateView(
        sliver: true,
        state: ref.watch(personalDayProvider),
        loadingLabel: 'Loading your personal day',
        errorMessage: 'Your personal day could not be loaded. Please retry.',
        retryLabel: 'Retry',
        onRetry: _refresh,
        builder: (day) => _content(context, day),
      ),
      sectionBox(const SizedBox(height: 24)),
    ],
  );

  Widget _content(BuildContext context, PersonalDay day) {
    final summary = day.summary;
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (dashboardUsedCache(ref, TaskMode.personal))
                const Text('Saved dashboard · Refresh for latest changes.'),
              Text('${day.date} · ${summary.timeZone}'),
              PersonalConflictPanel(
                conflicts: day.conflicts,
                zone: summary.timeZone,
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 700
                      ? 3
                      : constraints.maxWidth >= 400
                      ? 2
                      : 1;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final count in <(String, int)>[
                        ('Open tasks', summary.openTasks),
                        ('Completed tasks', summary.completedTasks),
                        ('Due today', summary.dueToday),
                        ('Overdue tasks', summary.overdueTasks),
                        ('Habits scheduled today', day.habits.length),
                        ('Focus minutes today', summary.focusMinutes),
                      ])
                        SizedBox(
                          width:
                              (constraints.maxWidth - 12 * (columns - 1)) /
                              columns,
                          child: DashboardCountCard(
                            label: count.$1,
                            count: count.$2,
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
              _heading(context, 'Today’s tasks'),
              Text(
                '${day.completedToday} of ${day.tasks.length} today’s tasks completed',
              ),
              if (day.tasks.isEmpty)
                const AppEmptyState(
                  message: 'No tasks due or scheduled today. Add a task or open Personal tasks.',
                ),
            ],
          ),
        ),
        LazySectionRows(
          count: day.tasks.length,
          builder: (context, index) => _task(context, day.tasks[index], day),
        ),
        if (day.overdue.isNotEmpty) ...[
          sectionBox(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                _heading(context, 'Earlier overdue tasks'),
              ],
            ),
          ),
          LazySectionRows(
            count: day.overdue.length,
            builder: (context, index) =>
                _task(context, day.overdue[index], day),
          ),
        ],
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              _heading(context, 'Today’s events'),
              if (day.events.isEmpty)
                const AppEmptyState(message: 'No personal events today.'),
            ],
          ),
        ),
        LazySectionRows(
          count: day.events.length,
          builder: (context, index) {
            final event = day.events[index];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${_instant(event.startsAt, summary.timeZone)} – ${_instant(event.endsAt, summary.timeZone)}',
                    ),
                    Text(
                      !event.endsAt.isAfter(summary.now)
                          ? 'Ended'
                          : !event.startsAt.isAfter(summary.now)
                          ? 'Ongoing'
                          : 'Upcoming',
                    ),
                    if (event.notes.isNotEmpty) Text(event.notes),
                    if (event.sourceType == CalendarSource.task)
                      TextButton(
                        onPressed: () => context.go(
                          TaskNavigation.detail(
                            TaskMode.personal,
                            event.sourceId!,
                          ),
                        ),
                        child: const Text('Open linked task'),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              _heading(context, 'Today’s habit actions'),
              const Text('Scheduled actions follow each habit’s time zone.'),
              if (day.habits.isEmpty)
                const AppEmptyState(
                  message: 'No habit actions scheduled today.',
                ),
            ],
          ),
        ),
        LazySectionRows(
          count: day.habits.length,
          builder: (context, index) {
            final action = day.habits[index];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      action.habit.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text('${action.date} · ${action.habit.timeZone}'),
                    Text(
                      action.reminderAt != null
                          ? 'Reminder ${_time(action.reminderAt!)}'
                          : action.habit.reminderMinute == null
                          ? 'Any time today · No reminder'
                          : 'Any time today · Reminder skipped for daylight saving',
                    ),
                    if (action.habit.notes.isNotEmpty) Text(action.habit.notes),
                    HabitProgressControl(
                      habit: action.habit,
                      now: summary.now,
                      allowDateSelection: false,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _task(BuildContext context, TaskDocument task, PersonalDay day) {
    final late = TaskDeadline.isOverdue(
      task.toDomain(),
      now: day.summary.now,
      today: DashboardCalculator.local(day.summary.now, day.summary.timeZone),
    );
    return Card(
      child: InkWell(
        onTap: () => context.go(
          TaskNavigation.detail(TaskMode.personal, task.metadata.id),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(task.title, style: Theme.of(context).textTheme.titleMedium),
              Text('${task.status.label}${late ? ' · Overdue' : ''}'),
              if (task.dueDate != null) Text('Due ${task.dueDate}'),
              if (task.repeat case final rule?)
                Text('Repeats ${rule.frequency.label.toLowerCase()}'),
              if (task.dueAt != null)
                Text('Due ${_instant(task.dueAt!, day.summary.timeZone)}'),
              if (task.startsAt != null)
                Text(
                  'Scheduled ${_instant(task.startsAt!, day.summary.timeZone)}',
                ),
              const Text('Open task'),
              if (task.checklist.items.isNotEmpty)
                Text(task.checklist.progressLabel),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _heading(BuildContext context, String text) => Semantics(
  header: true,
  child: Text(text, style: Theme.of(context).textTheme.titleLarge),
);

String _time(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
String _instant(DateTime value, String zone) {
  final local = DashboardCalculator.local(value, zone);
  return '${DashboardCalculator.dateKey(local)} ${_time(local)}';
}
