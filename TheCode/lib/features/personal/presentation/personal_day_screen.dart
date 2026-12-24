import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/workspace_actions.dart';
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
import 'eisenhower_screen.dart';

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
  Widget build(BuildContext context) {
    final state = ref.watch(personalDayProvider);
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Semantics(
                header: true,
                child: Text(
                  context.tr("Your day"),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 12),
              if (state case AsyncData(:final value) when !state.isLoading) ...[
                if (dashboardUsedCache(ref, TaskMode.personal))
                  Text(
                    context.tr("Saved dashboard · Refresh for latest changes."),
                  ),
                DashboardTotals(
                  onRefresh: _refresh,
                  data: value.summary,
                  habits: value.habits.length,
                ),
                const SizedBox(height: 12),
              ],
              WorkspaceActions(
                children: [
                  FilledButton.icon(
                    onPressed: () => context.go('/personal/tasks'),
                    icon: const Icon(Icons.checklist),
                    label: Text(context.tr("Tasks")),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/personal/tasks/new'),
                    icon: const Icon(Icons.add),
                    label: Text(context.tr("Add task")),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/personal/planner'),
                    icon: const Icon(Icons.view_week_outlined),
                    label: Text(context.tr("Open planner")),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/personal/focus'),
                    icon: const Icon(Icons.timer_outlined),
                    label: Text(context.tr("Focus on a task")),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/personal/habits'),
                    icon: const Icon(Icons.repeat),
                    label: Text(context.tr("Habits")),
                  ),
                  const GoalsButton(),
                  const ProjectsButton(),
                  const RoutinesButton(),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/personal/calendar'),
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(context.tr("Calendar")),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/personal/upcoming'),
                    icon: const Icon(Icons.event_note_outlined),
                    label: Text(context.tr("Upcoming activity")),
                  ),
                  if (ref.watch(quickNoteRepositoryProvider) != null)
                    const QuickNotesButton(),
                  if (state.isLoading || state.hasError)
                    OutlinedButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: Text(context.tr("Refresh")),
                    ),
                ],
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
        RepositoryStateView(
          sliver: true,
          state: state,
          loadingLabel: context.tr("Loading your day"),
          errorMessage: context.tr(
            "Your day could not be loaded. Please retry.",
          ),
          retryLabel: context.tr("Retry"),
          onRetry: _refresh,
          builder: (day) => _content(context, day),
        ),
        sectionBox(const SizedBox(height: 24)),
        sectionBox(const SuggestedOrderPreview()),
        sectionBox(const EisenhowerPreview()),
        sectionBox(const PersonalSummaryPreview()),
        sectionBox(const QuickNotePreview()),
        sectionBox(const GoalPreview()),
        sectionBox(const ProjectPreview()),
        sectionBox(const RoutinePreview()),
        sectionBox(const SizedBox(height: 24)),
      ],
    );
  }

  Widget _content(BuildContext context, PersonalDay day) {
    final summary = day.summary;
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PersonalConflictPanel(
                conflicts: day.conflicts,
                zone: summary.timeZone,
              ),
              _heading(context, context.tr("Today’s tasks")),
              Text(
                context.tr("{0} of {1} today’s tasks completed", [
                  day.completedToday,
                  day.tasks.length,
                ]),
              ),
              if (day.tasks.isEmpty)
                AppEmptyState(
                  message: context.tr(
                    "No tasks due or scheduled today. Add a task or open tasks.",
                  ),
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
                _heading(context, context.tr("Earlier overdue tasks")),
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
              _heading(context, context.tr("Today’s events")),
              if (day.events.isEmpty)
                AppEmptyState(message: context.tr("No personal events today.")),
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
                          ? context.tr("Ended")
                          : !event.startsAt.isAfter(summary.now)
                          ? context.tr("Ongoing")
                          : context.tr("Upcoming"),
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
                        child: Text(context.tr("Open linked task")),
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
              _heading(context, context.tr("Today’s habit actions")),
              Text(
                context.tr("Scheduled actions follow each habit’s time zone."),
              ),
              if (day.habits.isEmpty)
                AppEmptyState(
                  message: context.tr("No habit actions scheduled today."),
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
                          ? context.tr("Reminder {0}", [
                              _time(action.reminderAt!),
                            ])
                          : action.habit.reminderMinute == null
                          ? context.tr("Any time today · No reminder")
                          : context.tr(
                              "Any time today · Reminder skipped for daylight saving",
                            ),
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
    final domainTask = task.toDomain();
    final late = TaskDeadline.isOverdue(
      domainTask,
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
              Row(
                children: [
                  Icon(
                    domainTask.isCompleted
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    size: 20,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      task.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${context.tr(task.status.label)}${late ? context.tr(" · Overdue") : ''}',
                style: TextStyle(
                  color: late
                      ? Theme.of(context).colorScheme.error
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              if (task.dueDate != null)
                Text(
                  context.tr("Due {0}", [context.displayDate(task.dueDate)]),
                ),
              if (task.repeat case final rule?)
                Text(
                  context.tr("Repeats {0}", [
                    context.tr(rule.frequency.label.toLowerCase()),
                  ]),
                ),
              if (task.dueAt != null)
                Text(
                  context.tr("Due {0}", [
                    context.displayDate(
                      _instant(task.dueAt!, day.summary.timeZone),
                    ),
                  ]),
                ),
              if (task.startsAt != null)
                Text(
                  context.tr("Scheduled {0}", [
                    context.displayDate(
                      _instant(task.startsAt!, day.summary.timeZone),
                    ),
                  ]),
                ),
              Text(
                context.tr("Open task"),
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
              if (task.checklist.items.isNotEmpty)
                Text(context.feedback(task.checklist.progressLabel)),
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
