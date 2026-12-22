import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/timetable.dart';
import 'campus_providers.dart';

/// A single owner-bound snapshot serves every browsed week. The server queries
/// already filter on Campus and archived=false and page in document ID order.
final timetableRecordsProvider = FutureProvider.autoDispose<PlanningRecords>((
  ref,
) {
  if (!ref.watch(liveDashboardEnabledProvider)) {
    return ref
        .watch(campusDataProvider.future)
        .then((data) => data.sampleTimetable());
  }
  ref.watch(planningRevisionProvider(TaskMode.campus));
  return loadRepository(
    () => loadCampusSchedule(ref.watch(planningRepositoriesProvider)),
  );
}, retry: manualRepositoryRetry);

/// Shared by timetable refresh and a fresh check immediately before a write.
Future<PlanningRecords> loadCampusSchedule(PlanningRepositories r) async {
  const mode = TaskMode.campus;
  final owner = r.profile.ownerId;
  if ([
    r.courses.ownerId,
    r.meetings.ownerId,
    r.calendar.ownerId,
    r.tasks.ownerId,
  ].any((id) => id != owner)) {
    throw const RepositoryFailure(FailureKind.forbidden);
  }
  final values = await Future.wait<Object?>([
    r.profile.fetch(),
    r.courses.list(mode),
    r.meetings.list(mode),
    r.calendar.list(mode),
    r.tasks.list(mode),
  ]);
  final profile = values[0] as UserDocument?;
  if (profile == null) throw const RepositoryFailure(FailureKind.notFound);
  if (profile.metadata.ownerId != owner) {
    throw const RepositoryFailure(FailureKind.forbidden);
  }
  return PlanningRecords(
    ownerId: owner,
    timeZone: profile.timeZone,
    courses: values[1] as List<CourseDocument>,
    meetings: values[2] as List<MeetingDocument>,
    calendar: values[3] as List<CalendarDocument>,
    tasks: values[4] as List<TaskDocument>,
  );
}

final timetableProvider = Provider.autoDispose
    .family<AsyncValue<Timetable>, DateTime?>((ref, week) {
      final live = ref.watch(liveDashboardEnabledProvider);
      final now = live
          ? ref.watch(appNowProvider).asData?.value ??
                ref.read(appClockProvider)()
          : DateTime.utc(2026, 11, 11);
      final timeZone = live
          ? ref.watch(
              accountSettingsStateProvider.select((state) {
                final settings = state.asData?.value;
                return settings?.ready == true
                    ? settings!.settings.timeZone
                    : null;
              }),
            )
          : null;
      return ref
          .watch(timetableRecordsProvider)
          .whenData(
            (records) =>
                Timetable.compute(records, now, week: week, timeZone: timeZone),
          );
    });
