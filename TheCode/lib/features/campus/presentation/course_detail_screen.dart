import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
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
                    label: Text(context.tr("Courses")),
                  ),
                  TextButton(
                    onPressed: () => context.go('/campus'),
                    child: Text(context.tr("Campus dashboard")),
                  ),
                  TextButton(
                    onPressed: () => context.go('/campus/tasks'),
                    child: Text(context.tr("Campus tasks")),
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
                    child: Text(context.tr("Weekly timetable")),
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
                    child: Text(context.tr("Upcoming exams")),
                  ),
                  TextButton(
                    onPressed: () => context.go('/campus/assignments'),
                    child: Text(context.tr("View assignments")),
                  ),
                  TextButton(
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
              const SizedBox(height: 16),
              RepositoryStateView(
                state: ref.watch(courseDetailProvider(widget.courseId)),
                loadingLabel: context.tr("Loading course details"),
                errorMessage: context.tr(
                  "Course details could not be loaded. Please retry.",
                ),
                onRetry: _refresh,
                builder: (detail) => detail == null
                    ? AppEmptyState(
                        title: context.tr("Course not found"),
                        message: context.tr(
                          "Choose a course from your Campus course list.",
                        ),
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
            if (course.credits != null)
              context.tr("{0} credits", [course.credits]),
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
              label: Text(context.tr("Links and notes")),
            ),
          ),
        const SizedBox(height: 16),
        CourseProgress(metrics: detail.metrics),
        if (!course.archived) ...[
          _heading(context, context.tr("Weekly meetings")),
          CourseMeetings(detail: detail),
          _heading(context, context.tr("Study sessions")),
          if (detail.studySessions.isEmpty)
            Text(context.tr("No study sessions scheduled yet.")),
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
                      context.tr("{0} min planned · {1} min {2} sec focused", [
                        session.plan.durationMinutes,
                        session.actualMinutes,
                        session.focusedSeconds % 60,
                      ]),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.timer_outlined),
                      label: Text(context.tr("Open focus timer")),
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
              label: Text(context.tr("Schedule study session")),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: () => context.go(
                '/campus/study-slots?course=${course.metadata.id}',
              ),
              icon: const Icon(Icons.event_available_outlined),
              label: Text(context.tr("Find study time")),
            ),
          ),
          _heading(context, context.tr("Exams")),
          if (detail.exams.isEmpty)
            Text(context.tr("No exams for this course yet.")),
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
                    Text(
                      context.tr("{0} min · {1}", [
                        exam.durationMinutes,
                        exam.location,
                      ]),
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
                builder: (_) => ExamDialog(
                  course: course,
                  zone: detail.timeZone,
                  now: detail.now,
                ),
              ),
              icon: const Icon(Icons.add),
              label: Text(context.tr("Add exam")),
            ),
          ),
        ],
        _heading(context, context.tr("Assignments")),
        if (!course.archived)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: () => context.go(
                '/campus/courses/${Uri.encodeComponent(course.metadata.id)}/assignments/new',
              ),
              icon: const Icon(Icons.add),
              label: Text(context.tr("Add assignment")),
            ),
          ),
        Text(
          context.tr("{0} assignments · All statuses · Due date order", [
            detail.assignments.length,
          ]),
        ),
        Text(
          context.tr(
            "Times shown in {0}. Date-only deadlines keep their calendar date.",
            [detail.timeZone],
          ),
        ),
        if (detail.assignments.isEmpty)
          AppEmptyState(
            title: context.tr("No linked assignments"),
            message: context.tr(
              "Assignments linked to this course will appear here.",
            ),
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
                      context.tr("{0} · {1} priority{2}", [
                        context.tr(task.status.label),
                        context.tr(task.priority.label),
                        context.tr(detail.isOverdue(task) ? ' · Overdue' : ''),
                      ]),
                    ),
                    if (task.checklist.items.isNotEmpty)
                      Text(context.feedback(task.checklist.subtaskProgress)),
                    Text(
                      task.dueAt != null
                          ? context.tr("Due {0}", [
                              context.displayDate(
                                _instant(task.dueAt!, detail.timeZone),
                              ),
                            ])
                          : task.dueDate != null
                          ? context.tr("Due {0} · All day", [
                              context.displayDate(task.dueDate),
                            ])
                          : context.tr("No due date"),
                    ),
                    Text(context.tr("Open assignment")),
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
        _heading(context, context.tr("Upcoming events")),
        Text(
          course.archived
              ? context.tr(
                  "This course is archived. Upcoming events are hidden; linked assignments are retained.",
                )
              : context.tr(
                  "Next 7 calendar days, including ongoing events · {0}",
                  [detail.timeZone],
                ),
        ),
        if (!course.archived && detail.events.isEmpty)
          AppEmptyState(
            title: context.tr("No upcoming events"),
            message: context.tr(
              "No linked classes, deadlines or calendar events in the next 7 days.",
            ),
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
                        ? context.tr("{0} · All day", [
                            context.displayDate(
                              DashboardCalculator.dateKey(
                                DashboardCalculator.local(
                                  event.at,
                                  detail.timeZone,
                                ),
                              ),
                            ),
                          ])
                        : '${_instant(event.at, detail.timeZone)}${event.until == null ? '' : ' – ${_instant(event.until!, detail.timeZone)}'}',
                  ),
                  if (!event.allDay &&
                      event.at.isBefore(detail.now) &&
                      (event.until?.isAfter(detail.now) ?? false))
                    Text(context.tr("Ongoing")),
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
                      child: Text(context.tr("Open assignment")),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
