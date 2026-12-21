import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/upcoming_exams.dart';
import 'campus_providers.dart';

final examRecordsProvider = FutureProvider.autoDispose<PlanningRecords>((ref) {
  if (!ref.watch(liveDashboardEnabledProvider)) {
    return ref
        .watch(campusDataProvider.future)
        .then((data) => data.sampleExams());
  }
  const mode = TaskMode.campus;
  ref.watch(planningRevisionProvider(mode));
  return loadRepository(() async {
    final r = ref.watch(planningRepositoriesProvider);
    final owner = r.profile.ownerId;
    if (r.courses.ownerId != owner || r.calendar.ownerId != owner) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final values = await Future.wait<Object?>([
      r.profile.fetch(),
      r.courses.list(mode),
      r.calendar.exams(),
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
      calendar: values[2] as List<CalendarDocument>,
    );
  });
}, retry: manualRepositoryRetry);

final sampleExamNow = DateTime.utc(2026, 11, 11, 9);

/// One timer for the entire list. Re-read the clock on each tick so suspended
/// frames and late timers never accumulate drift or trigger Firestore reads.
final upcomingExamsProvider = Provider.autoDispose<AsyncValue<UpcomingExams>>((
  ref,
) {
  final live = ref.watch(liveDashboardEnabledProvider);
  final now = live ? ref.watch(appClockProvider)() : sampleExamNow;
  final zone = live
      ? ref.watch(
          accountSettingsStateProvider.select((state) {
            final settings = state.asData?.value;
            return settings?.ready == true ? settings!.settings.timeZone : null;
          }),
        )
      : null;
  final result = ref
      .watch(examRecordsProvider)
      .whenData(
        (records) => UpcomingExams.compute(records, now, timeZone: zone),
      );
  final delay = result.asData?.value.nextChange;
  if (live && delay != null) {
    final timer = Timer(delay, ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return result;
});
