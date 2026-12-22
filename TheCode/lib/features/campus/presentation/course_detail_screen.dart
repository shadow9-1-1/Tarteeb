import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/domain/dashboard.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_navigation.dart';
import '../application/course_detail_providers.dart';
import '../domain/course_detail.dart';
import 'course_management.dart';
import 'course_event_dialog.dart';
import 'course_meetings.dart';
import 'course_progress.dart';
import 'exam_dialog.dart';
import '../../shared/reminders/domain/reminder.dart';
import '../../shared/reminders/presentation/reminder_control.dart';

class CourseDetailScreen extends ConsumerStatefulWidget {
  const CourseDetailScreen({required this.courseId, super.key});
  final String courseId;
  @override
  ConsumerState<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends ConsumerState<CourseDetailScreen>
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

  void _refresh() {
    ref.invalidate(courseDetailRecordsProvider(widget.courseId));
    ref.invalidate(courses.item((TaskMode.campus, widget.courseId)));
  }

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: () => context.go('/campus/courses'),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Courses'),
                  ),
                  TextButton(
                    onPressed: () => context.go('/campus'),
                    child: const Text('Campus dashboard'),
                  ),
                  TextButton(
                    onPressed: () => context.go('/campus/tasks'),
                    child: const Text('Campus tasks'),
                  ),
                  TextButton(
                    onPressed: () {
                      if (GoRouterState.of(context).extra == 'timetable' &&
                          context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/campus/classes');
                      }
                    },
                    child: const Text('Weekly timetable'),
                  ),
                  TextButton(
                    onPressed: () {
                      if (GoRouterState.of(context).extra == 'exams' &&
                          context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/campus/exams');
                      }
                    },
                    child: const Text('Upcoming exams'),
                  ),
                  TextButton(
                    onPressed: () => context.go('/campus/assignments'),
                    child: const Text('View assignments'),
                  ),
                  TextButton(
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
              const SizedBox(height: 16),
              RepositoryStateView(
                state: ref.watch(courseDetailProvider(widget.courseId)),
                loadingLabel: 'Loading course details',
                errorMessage:
                    'Course details could not be loaded. Please retry.',
                onRetry: _refresh,
                builder: (detail) => detail == null
                    ? const AppEmptyState(
                        title: 'Course not found',
                        message:
                            'Choose a course from your Campus course list.',
                      )
                    : _content(context, detail),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    ),
  );
  String _instant(DateTime instant, String zone) {
    final local = DashboardCalculator.local(instant, zone);
    return '${DashboardCalculator.dateKey(local)} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _openTask(String id) async {
    await context.push(TaskNavigation.detail(TaskMode.campus, id));
    if (mounted) _refresh();
  }

  Widget _content(BuildContext context, CourseDetail detail) {
    final course = detail.course;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            '${course.code} · ${course.title}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          [
            course.term,
            course.instructor,
            course.room,
            if (course.credits != null) '${course.credits} credits',
          ].where((s) => s.isNotEmpty).join(' · '),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Icon(
            Icons.school_outlined,
            color: Color(
              int.parse('FF${course.color.substring(1)}', radix: 16),
            ),
          ),
        ),
        const SizedBox(height: 12),
        CourseManagement(courseId: widget.courseId),
        if (!course.archived)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: () =>
                  context.go('/campus/resources/${course.metadata.id}'),
              icon: const Icon(Icons.folder_open_outlined),
              label: const Text('Links and notes'),
            ),
          ),
        const SizedBox(height: 16),
        CourseProgress(metrics: detail.metrics),
        if (!course.archived) ...[
          _heading(context, 'Weekly meetings'),
          CourseMeetings(detail: detail),
          _heading(context, 'Study sessions'),
          if (detail.studySessions.isEmpty)
            const Text('No study sessions scheduled yet.'),
          for (final session in detail.studySessions)
            Card(
              key: ValueKey('study-plan-${session.plan.metadata.id}'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      '${_instant(session.plan.startsAt, detail.timeZone)} · ${detail.timeZone}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${session.plan.durationMinutes} min planned · ${session.actualMinutes} min ${session.focusedSeconds % 60} sec focused',
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.timer_outlined),
                      label: const Text('Open focus timer'),
                      onPressed: () => context.push(
                        Uri(
                          path: '/campus/focus',
                          queryParameters: {'study': session.plan.metadata.id},
                        ).toString(),
                        extra: 'study',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => CourseEventDialog(
                  course: course,
                  zone: detail.timeZone,
                  now: detail.now,
                  study: true,
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Schedule study session'),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: () => context.go(
                '/campus/study-slots?course=${course.metadata.id}',
              ),
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Find study time'),
            ),
          ),
          _heading(context, 'Exams'),
          if (detail.exams.isEmpty) const Text('No exams for this course yet.'),
          for (final exam in detail.exams)
            Card(
              key: ValueKey('course-exam-${exam.metadata.id}'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      '${_instant(exam.startsAt, detail.timeZone)} · ${detail.timeZone}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text('${exam.durationMinutes} min · ${exam.location}'),
                  ],
                ),
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => ExamDialog(
                  course: course,
                  zone: detail.timeZone,
                  now: detail.now,
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add exam'),
            ),
          ),
        ],
        _heading(context, 'Assignments'),
        if (!course.archived)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: () => context.go(
                '/campus/courses/${Uri.encodeComponent(course.metadata.id)}/assignments/new',
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add assignment'),
            ),
          ),
        Text(
          '${detail.assignments.length} assignments · All statuses · Due date order',
        ),
        Text(
          'Times shown in ${detail.timeZone}. Date-only deadlines keep their calendar date.',
        ),
        if (detail.assignments.isEmpty)
          const AppEmptyState(
            title: 'No linked assignments',
            message: 'Assignments linked to this course will appear here.',
          ),
        for (final task in detail.assignments)
          Card(
            key: ValueKey('course-assignment-${task.metadata.id}'),
            child: InkWell(
              onTap: () => _openTask(task.metadata.id),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${task.status.label} · ${task.priority.label} priority${detail.isOverdue(task) ? ' · Overdue' : ''}',
                    ),
                    if (task.checklist.items.isNotEmpty)
                      Text(task.checklist.subtaskProgress),
                    Text(
                      task.dueAt != null
                          ? 'Due ${_instant(task.dueAt!, detail.timeZone)}'
                          : task.dueDate != null
                          ? 'Due ${task.dueDate} · All day'
                          : 'No due date',
                    ),
                    const Text('Open assignment'),
                    if (!course.archived)
                      if (ReminderTargets.task(task.toDomain())
                          case final target?)
                        ReminderControl(
                          key: ValueKey(
                            '${course.metadata.ownerId}/${target.source.key}',
                          ),
                          source: target.source,
                          dateOnly: target.date != null,
                        ),
                  ],
                ),
              ),
            ),
          ),
        _heading(context, 'Upcoming events'),
        Text(
          course.archived
              ? 'This course is archived. Upcoming events are hidden; linked assignments are retained.'
              : 'Next 7 calendar days, including ongoing events · ${detail.timeZone}',
        ),
        if (!course.archived && detail.events.isEmpty)
          const AppEmptyState(
            title: 'No upcoming events',
            message: 'No linked classes, deadlines or calendar events in the next 7 days.',
          ),
        for (final event in detail.events)
          Card(
            key: ValueKey('course-event-${event.identity}'),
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
                    event.allDay
                        ? '${DashboardCalculator.dateKey(DashboardCalculator.local(event.at, detail.timeZone))} · All day'
                        : '${_instant(event.at, detail.timeZone)}${event.until == null ? '' : ' – ${_instant(event.until!, detail.timeZone)}'}',
                  ),
                  if (!event.allDay &&
                      event.at.isBefore(detail.now) &&
                      (event.until?.isAfter(detail.now) ?? false))
                    const Text('Ongoing'),
                  if (event.detail.isNotEmpty) Text(event.detail),
                  if (detail.eventReminders[event.identity] case final target?)
                    ReminderControl(
                      key: ValueKey(
                        '${course.metadata.ownerId}/${target.source.key}',
                      ),
                      source: target.source,
                      dateOnly: target.date != null,
                    ),
                  if ((event.sourceKind ?? event.kind) == ActivityKind.task)
                    TextButton(
                      onPressed: () => _openTask(event.sourceId ?? event.id),
                      child: const Text('Open assignment'),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
