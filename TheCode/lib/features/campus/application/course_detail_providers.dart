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
        if (course.metadata.ownerId != owner) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        final values = await Future.wait<Object?>([
          r.profile.fetch(),
          r.tasks.list(TaskMode.campus),
          r.meetings.forCourse(id),
          r.calendar.list(TaskMode.campus),
        ]);
        final profile = values[0] as UserDocument?;
        if (profile == null) {
          throw const RepositoryFailure(FailureKind.notFound);
        }
        if (profile.metadata.ownerId != owner) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        final calendar = values[3] as List<CalendarDocument>;
        final hasPlans =
            !course.archived &&
            calendar.any(
              (e) => e.isStudySession && e.sourceId == id && !e.archived,
            );
        return PlanningRecords(
          ownerId: owner,
          timeZone: profile.timeZone,
          courses: [course],
          tasks: values[1] as List<TaskDocument>,
          meetings: values[2] as List<MeetingDocument>,
          calendar: calendar,
          focus: hasPlans ? await r.focus.forCourse(id) : const [],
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
