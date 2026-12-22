import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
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
    final label = TaskNavigation.label(mode);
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
                    label: Text(context.tr('$label dashboard')),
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
                  _ => context.tr('Your ${mode.name} day'),
                }, style: Theme.of(context).textTheme.headlineSmall),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => context.go(TaskNavigation.list(mode)),
                    icon: const Icon(Icons.checklist),
                    label: Text(context.tr('$label tasks')),
                  ),
                  if (mode == TaskMode.campus && widget.section != 'courses')
                    OutlinedButton(
                      onPressed: () => context.go('/campus/courses'),
                      child: Text(context.tr("Courses")),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/classes'),
                      icon: const Icon(Icons.date_range_outlined),
                      label: Text(context.tr("Weekly timetable")),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/study-slots'),
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(context.tr("Find study time")),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/exams'),
                      icon: const Icon(Icons.event_note_outlined),
                      label: Text(context.tr("Upcoming exams")),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/gpa'),
                      icon: const Icon(Icons.calculate_outlined),
                      label: Text(context.tr("GPA estimator")),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/resources'),
                      icon: const Icon(Icons.folder_open_outlined),
                      label: Text(context.tr("Resources")),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton(
                      onPressed: () => context.go('/campus/assignments'),
                      child: Text(context.tr("View assignments")),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton(
                      onPressed: () => context.go('/campus/reminders'),
                      child: Text(context.tr("Campus reminders")),
                    ),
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
          state: ref.watch(dashboardViewModelProvider(mode)),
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
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (dashboardUsedCache(ref, data.mode))
                Text(
                  context.tr("Saved dashboard · Refresh for latest changes."),
                ),
              Text(
                '${context.displayDate(DashboardCalculator.dateKey(DashboardCalculator.local(data.now, data.timeZone)))} · ${data.timeZone}',
              ),
              const SizedBox(height: 16),
              if (section == null) ...[
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth >= 700
                        ? (constraints.maxWidth - 24) / 3
                        : constraints.maxWidth >= 400
                        ? (constraints.maxWidth - 12) / 2
                        : constraints.maxWidth;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final entry in <(String, int)>[
                          (context.tr("Open tasks"), data.openTasks),
                          (context.tr("Completed tasks"), data.completedTasks),
                          (context.tr("Due today"), data.dueToday),
                          (context.tr("Overdue tasks"), data.overdueTasks),
                          if (data.mode == TaskMode.campus) ...[
                            (context.tr("Active courses"), data.courses.length),
                            (
                              context.tr("Classes in next 7 days"),
                              data.classes,
                            ),
                          ] else ...[
                            (
                              context.tr("Habits scheduled today"),
                              data.habitsToday,
                            ),
                            (
                              context.tr("Focus minutes today"),
                              data.focusMinutes,
                            ),
                          ],
                        ])
                          SizedBox(
                            width: width,
                            child: DashboardCountCard(
                              label: entry.$1,
                              count: entry.$2,
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
              ],
            ],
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
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('{0}', [count]),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text(label),
          ],
        ),
      ),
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
              Text(
                activity.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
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
