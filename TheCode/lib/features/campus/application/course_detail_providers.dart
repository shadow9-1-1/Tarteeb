import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/course_detail.dart';

/// Uses the existing server-only users/{uid} queries filtered to Campus and
/// non-archived records. Stable IDs resolve both direct and indirect links.
final courseDetailRecordsProvider = FutureProvider.autoDispose
    .family<PlanningRecords?, String>((ref, id) {
      ref.watch(planningRevisionProvider(TaskMode.campus));
      return loadRepository(() async {
        validateDocumentId(id);
        final r = ref.watch(planningRepositoriesProvider);
        final owner = r.courses.ownerId;
        if ([
          r.profile.ownerId,
          r.tasks.ownerId,
          r.meetings.ownerId,
          r.calendar.ownerId,
          r.focus.ownerId,
        ].any((value) => value != owner)) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        final course = await r.courses.fetch(id, TaskMode.campus);
        if (course == null) return null;
        if (course.metadata.ownerId != owner || course.metadata.id != id) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        final values = await Future.wait<Object?>([
          r.profile.fetch(),
          r.tasks.list(TaskMode.campus),
          r.meetings.forCourse(id),
          r.calendar.list(TaskMode.campus),
          r.focus.forCourse(id),
        ]);
        final profile = values[0] as UserDocument?;
        if (profile == null) {
          throw const RepositoryFailure(FailureKind.notFound);
        }
        if (profile.metadata.ownerId != owner) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        final tasks = values[1] as List<TaskDocument>;
        final assignmentRuns = await r.focus.forAssignments({
          for (final task in tasks)
            if (task.courseId == id &&
                !task.archived &&
                task.mode == TaskMode.campus)
              task.metadata.id,
        });
        return PlanningRecords(
          ownerId: owner,
          timeZone: profile.timeZone,
          courses: [course],
          tasks: tasks,
          meetings: values[2] as List<MeetingDocument>,
          calendar: values[3] as List<CalendarDocument>,
          focus: [...values[4] as List<FocusDocument>, ...assignmentRuns],
        );
      });
    }, retry: manualRepositoryRetry);

final courseDetailProvider = FutureProvider.autoDispose
    .family<CourseDetail?, String>((ref, id) async {
      final records = ref.watch(courseDetailRecordsProvider(id).future);
      final now =
          ref.watch(appNowProvider).asData?.value ??
          ref.read(appClockProvider)();
      final settings = ref.watch(accountSettingsStateProvider).asData?.value;
      final snapshot = await records;
      return snapshot == null
          ? null
          : CourseDetailCalculator.compute(
              snapshot,
              id,
              now,
              timeZone: settings?.ready == true
                  ? settings!.settings.timeZone
                  : null,
            );
    }, retry: manualRepositoryRetry);
