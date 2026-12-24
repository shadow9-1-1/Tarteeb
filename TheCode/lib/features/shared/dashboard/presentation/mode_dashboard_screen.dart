import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/workspace_actions.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/lazy_sections.dart';
import '../../../../core/widgets/repository_state_view.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/presentation/task_navigation.dart';
import '../application/dashboard_view_model.dart';
import '../domain/dashboard.dart';

/// Shared live dashboard, embedded in the mode workspace's scroll view.
class ModeDashboardScreen extends ConsumerStatefulWidget {
  const ModeDashboardScreen({
    required this.mode,
    this.section,
    this.courseId,
    this.courseManagement,
    super.key,
  });
  final TaskMode mode;
  final String? section, courseId;
  final Widget? courseManagement;
  @override
  ConsumerState<ModeDashboardScreen> createState() =>
      _ModeDashboardScreenState();
}

class _ModeDashboardScreenState extends ConsumerState<ModeDashboardScreen>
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() => refreshDashboard(ref, widget.mode);
  @override
  Widget build(BuildContext context) {
    final mode = widget.mode;
    final state = ref.watch(dashboardViewModelProvider(mode));
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              if (widget.section != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => context.go('/${mode.name}'),
                    icon: const Icon(Icons.arrow_back),
                    label: Text(context.tr('Home')),
                  ),
                ),
              Semantics(
                header: true,
                child: Text(switch (widget.section) {
                  'deadlines' => context.tr("Upcoming deadlines"),
                  'courses' => context.tr("Your courses"),
                  'course' => context.tr("Course activity"),
                  'planner' => context.tr("Your daily planner"),
                  'upcoming' => context.tr("Upcoming activity"),
                  _ => context.tr('Today'),
                }, style: Theme.of(context).textTheme.headlineMedium),
              ),
              const SizedBox(height: 12),
              if (state case AsyncData(:final value) when !state.isLoading) ...[
                if (dashboardUsedCache(ref, mode))
                  Text(
                    context.tr("Saved dashboard · Refresh for latest changes."),
                  ),
                if (widget.section == null) ...[
                  DashboardTotals(onRefresh: _refresh, data: value),
                  const SizedBox(height: 12),
                ],
              ],
              WorkspaceActions(
                children: [
                  FilledButton.icon(
                    onPressed: () => context.go(TaskNavigation.list(mode)),
                    icon: const Icon(Icons.checklist),
                    label: Text(context.tr('Tasks')),
                  ),
                  if (widget.section == null)
                    OutlinedButton.icon(
                      onPressed: () => context.go(TaskNavigation.create(mode)),
                      icon: const Icon(Icons.add),
                      label: Text(context.tr("Add task")),
                    ),
                  if (mode == TaskMode.campus && widget.section == null) ...[
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/courses'),
                      icon: const Icon(Icons.menu_book_outlined),
                      label: Text(context.tr("Courses")),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/classes'),
                      icon: const Icon(Icons.date_range_outlined),
                      label: Text(context.tr("Weekly timetable")),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/study-slots'),
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(context.tr("Find study time")),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/exams'),
                      icon: const Icon(Icons.event_note_outlined),
                      label: Text(context.tr("Upcoming exams")),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/gpa'),
                      icon: const Icon(Icons.calculate_outlined),
                      label: Text(context.tr("GPA estimator")),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/resources'),
                      icon: const Icon(Icons.folder_open_outlined),
                      label: Text(context.tr("Resources")),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/assignments'),
                      icon: const Icon(Icons.assignment_outlined),
                      label: Text(context.tr("View assignments")),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/reminders'),
                      icon: const Icon(Icons.notifications_none),
                      label: Text(context.tr("Reminders")),
                    ),
                  ],
                  if (widget.section != null ||
                      state.isLoading ||
                      state.hasError)
                    OutlinedButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: Text(context.tr("Refresh")),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              if (widget.courseManagement != null) ...[
                widget.courseManagement!,
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
        RepositoryStateView(
          sliver: true,
          state: state,
          loadingLabel: context.tr("Loading your dashboard"),
          errorMessage: context.tr(
            "Your dashboard could not be loaded. Please retry.",
          ),
          retryLabel: context.tr("Retry"),
          onRetry: _refresh,
          builder: (data) => _content(context, data),
        ),
        sectionBox(const SizedBox(height: 24)),
      ],
    );
  }

  Widget _content(BuildContext context, ModeDashboard data) {
    final section = widget.section;
    final courses = data.courses
        .where((c) => section != 'course' || c.metadata.id == widget.courseId)
        .toList();
    final activities = data.upcoming
        .where(
          (a) => switch (section) {
            'deadlines' => (a.sourceKind ?? a.kind) == ActivityKind.task,
            'course' => a.courseId == widget.courseId,
            _ => true,
          },
        )
        .toList();
    final visible = section == null ? activities.take(6).toList() : activities;
    return SliverMainAxisGroup(
      slivers: [
        if (section != null)
          sectionBox(
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                '${context.displayDate(DashboardCalculator.dateKey(DashboardCalculator.local(data.now, data.timeZone)))} · ${data.timeZone}',
              ),
            ),
          ),
        if (section == 'courses' || section == 'course') ...[
          if (courses.isEmpty)
            sectionBox(
              AppEmptyState(
                title: section == 'course'
                    ? context.tr("No active course")
                    : context.tr("No courses yet"),
                message: context.tr("Your saved active courses appear here."),
              ),
            ),
          LazySectionRows(
            count: courses.length,
            builder: (context, index) {
              final course = courses[index];
              return Card(
                child: InkWell(
                  onTap: section == 'course'
                      ? null
                      : () => context.go(
                          '/campus/courses/${Uri.encodeComponent(course.metadata.id)}',
                        ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.school_outlined,
                          color: Color(
                            int.parse(
                              'FF${course.color.substring(1)}',
                              radix: 16,
                            ),
                          ),
                        ),
                        Text(
                          '${course.code} · ${course.title}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          [
                            course.term,
                            course.instructor,
                            course.room,
                            if (course.credits != null)
                              context.tr("{0} credits", [course.credits]),
                          ].where((s) => s.isNotEmpty).join(' · '),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
        if (section != 'courses' &&
            !(section == 'course' && courses.isEmpty)) ...[
          sectionBox(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (section != 'upcoming')
                  Semantics(
                    header: true,
                    child: Text(
                      context.tr("Upcoming activity"),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                Text(
                  context.tr(
                    "Next 7 calendar days, including ongoing activity.",
                  ),
                ),
                const SizedBox(height: 12),
                if (activities.isEmpty)
                  AppEmptyState(
                    title: context.tr("Nothing upcoming"),
                    message: context.tr(
                      "Scheduled tasks and activities will appear here. Unscheduled tasks are included in the summary counts.",
                    ),
                  ),
              ],
            ),
          ),
          LazySectionRows(
            count: visible.length,
            builder: (context, index) => DashboardActivityCard(
              activity: visible[index],
              dashboard: data,
            ),
          ),
          if (section == null && activities.length > 6)
            sectionBox(
              TextButton(
                onPressed: () => context.go('/${data.mode.name}/upcoming'),
                child: Text(
                  context.tr("View all {0} activities", [activities.length]),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class DashboardTotals extends StatelessWidget {
  const DashboardTotals({
    required this.data,
    required this.onRefresh,
    this.habits,
    super.key,
  });
  final ModeDashboard data;
  final VoidCallback onRefresh;
  final int? habits;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final date = DashboardCalculator.local(data.now, data.timeZone);
    final entries = [
      (context.tr("Open tasks"), data.openTasks),
      (context.tr("Completed tasks"), data.completedTasks),
      (context.tr("Due today"), data.dueToday),
      (context.tr("Overdue tasks"), data.overdueTasks),
      if (data.mode == TaskMode.campus) ...[
        (context.tr("Active courses"), data.courses.length),
        (context.tr("Classes in next 7 days"), data.classes),
      ] else ...[
        (context.tr("Habits scheduled today"), habits ?? data.habitsToday),
        (context.tr("Focus minutes today"), data.focusMinutes),
      ],
    ];
    return Card(
      color: AppTheme.charcoal,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '${MaterialLocalizations.of(context).formatMediumDate(date)} · ${data.timeZone}',
                    style: type.titleSmall!.copyWith(color: Colors.white),
                  ),
                ),
                TextButton.icon(
                  onPressed: onRefresh,
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.sky,
                    iconColor: AppTheme.sky,
                  ),
                  icon: const Icon(Icons.refresh),
                  label: Text(context.tr("Refresh")),
                ),
              ],
            ),
            const Divider(color: Colors.white24, height: 1),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final width =
                    constraints.maxWidth *
                    12 /
                    MediaQuery.textScalerOf(context).scale(12);
                final columns = width >= 840
                    ? 6
                    : width >= 270
                    ? 3
                    : width >= 180
                    ? 2
                    : 1;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final (label, count) in entries)
                      SizedBox(
                        width:
                            (constraints.maxWidth - 12 * (columns - 1)) /
                            columns,
                        child: DashboardCountCard(label: label, count: count),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardCountCard extends StatelessWidget {
  const DashboardCountCard({
    required this.label,
    required this.count,
    super.key,
  });
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.tr('{0}: {1}', [label, count]),
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('{0}', [count]),
          style: Theme.of(context).textTheme.headlineMedium!
              .copyWith(color: Colors.white),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall!
              .copyWith(color: Colors.white70),
        ),
      ],
    ),
  );
}

class DashboardActivityCard extends StatelessWidget {
  const DashboardActivityCard({
    required this.activity,
    required this.dashboard,
    super.key,
  });
  final UpcomingActivity activity;
  final ModeDashboard dashboard;
  @override
  Widget build(BuildContext context) {
    final local = DashboardCalculator.local(activity.at, dashboard.timeZone);
    final ongoing =
        !activity.allDay &&
        activity.at.isBefore(dashboard.now) &&
        (activity.until?.isAfter(dashboard.now) ?? false);
    final time = activity.allDay
        ? context.tr("All day")
        : context.displayTime(local);
    final isTask = (activity.sourceKind ?? activity.kind) == ActivityKind.task;
    final destination = isTask
        ? TaskNavigation.detail(
            dashboard.mode,
            activity.sourceId ?? activity.id,
          )
        : activity.courseId == null
        ? null
        : '/campus/courses/${Uri.encodeComponent(activity.courseId!)}';
    return Card(
      child: InkWell(
        onTap: destination == null ? null : () => context.go(destination),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    switch (activity.sourceKind ?? activity.kind) {
                      ActivityKind.task => Icons.check_circle_outline,
                      ActivityKind.meeting => Icons.school_outlined,
                      ActivityKind.habit => Icons.repeat,
                      ActivityKind.calendar => Icons.event_outlined,
                    },
                    size: 20,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      activity.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${context.displayDate(DashboardCalculator.dateKey(local))} · $time${ongoing ? context.tr(" · Ongoing") : ''}',
              ),
              if (activity.detail.isNotEmpty) Text(activity.detail),
              if (destination != null)
                Text(
                  isTask ? context.tr("Open task") : context.tr("Open course"),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
