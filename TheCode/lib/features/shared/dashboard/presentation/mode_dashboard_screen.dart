import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
                    label: Text('$label dashboard'),
                  ),
                ),
              Semantics(
                header: true,
                child: Text(switch (widget.section) {
                  'deadlines' => 'Upcoming deadlines',
                  'courses' => 'Your courses',
                  'course' => 'Course activity',
                  'planner' => 'Your daily planner',
                  'upcoming' => 'Upcoming activity',
                  _ => 'Your ${mode.name} day',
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
                    label: Text('$label tasks'),
                  ),
                  if (mode == TaskMode.campus && widget.section != 'courses')
                    OutlinedButton(
                      onPressed: () => context.go('/campus/courses'),
                      child: const Text('Courses'),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/classes'),
                      icon: const Icon(Icons.date_range_outlined),
                      label: const Text('Weekly timetable'),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/study-slots'),
                      icon: const Icon(Icons.event_available_outlined),
                      label: const Text('Find study time'),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/exams'),
                      icon: const Icon(Icons.event_note_outlined),
                      label: const Text('Upcoming exams'),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/gpa'),
                      icon: const Icon(Icons.calculate_outlined),
                      label: const Text('GPA estimator'),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton.icon(
                      onPressed: () => context.go('/campus/resources'),
                      icon: const Icon(Icons.folder_open_outlined),
                      label: const Text('Resources'),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton(
                      onPressed: () => context.go('/campus/assignments'),
                      child: const Text('View assignments'),
                    ),
                  if (mode == TaskMode.campus)
                    OutlinedButton(
                      onPressed: () => context.go('/campus/reminders'),
                      child: const Text('Campus reminders'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh'),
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
          loadingLabel: 'Loading your dashboard',
          errorMessage: 'Your dashboard could not be loaded. Please retry.',
          retryLabel: 'Retry',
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
                const Text('Saved dashboard · Refresh for latest changes.'),
              Text(
                '${DashboardCalculator.dateKey(DashboardCalculator.local(data.now, data.timeZone))} · ${data.timeZone}',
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
                          ('Open tasks', data.openTasks),
                          ('Completed tasks', data.completedTasks),
                          ('Due today', data.dueToday),
                          ('Overdue tasks', data.overdueTasks),
                          if (data.mode == TaskMode.campus) ...[
                            ('Active courses', data.courses.length),
                            ('Classes in next 7 days', data.classes),
                          ] else ...[
                            ('Habits scheduled today', data.habitsToday),
                            ('Focus minutes today', data.focusMinutes),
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
                    ? 'No active course'
                    : 'No courses yet',
                message: 'Your saved active courses appear here.',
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
                              '${course.credits} credits',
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
                    'Upcoming activity',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const Text('Next 7 calendar days, including ongoing activity.'),
                const SizedBox(height: 12),
                if (activities.isEmpty)
                  const AppEmptyState(
                    title: 'Nothing upcoming',
                    message: 'Scheduled tasks and activities will appear here. Unscheduled tasks are included in the summary counts.',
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
                child: Text('View all ${activities.length} activities'),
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
    label: '$label: $count',
    excludeSemantics: true,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$count', style: Theme.of(context).textTheme.headlineMedium),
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
        ? 'All day'
        : '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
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
                '${DashboardCalculator.dateKey(local)} · $time${ongoing ? ' · Ongoing' : ''}',
              ),
              if (activity.detail.isNotEmpty) Text(activity.detail),
              if (destination != null)
                Text(
                  isTask ? 'Open task' : 'Open course',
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
