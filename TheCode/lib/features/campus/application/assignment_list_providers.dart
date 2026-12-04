import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/assignment_order.dart';

/// One owner-scoped Campus task query, followed by one point read per distinct
/// linked course ID. Point reads retain archived course labels. Sorting does not
/// repeat these reads, and a failed read is never treated as an absent course.
final assignmentRecordsProvider = FutureProvider.autoDispose<PlanningRecords>((
  ref,
) {
  ref.watch(planningRevisionProvider(TaskMode.campus));
  final r = ref.watch(planningRepositoriesProvider);
  return loadRepository(() async {
    final owner = r.tasks.ownerId;
    if (r.courses.ownerId != owner || r.profile.ownerId != owner) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final values = await Future.wait<Object?>([
      r.tasks.list(TaskMode.campus),
      r.profile.fetch(),
    ]);
    final tasks = values[0] as List<TaskDocument>;
    final profile = values[1] as UserDocument?;
    if (profile == null) throw const RepositoryFailure(FailureKind.notFound);
    if (profile.metadata.ownerId != owner ||
        tasks.any((task) => task.metadata.ownerId != owner)) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final ids = tasks
        .where((t) => t.mode == TaskMode.campus && !t.archived)
        .map((t) => t.courseId)
        .whereType<String>()
        .toSet();
    final linked = await Future.wait([
      for (final id in ids) r.courses.fetch(id, TaskMode.campus),
    ]);
    return PlanningRecords(
      ownerId: owner,
      timeZone: profile.timeZone,
      tasks: tasks,
      courses: linked.whereType<CourseDocument>().toList(),
    );
  });
}, retry: manualRepositoryRetry);

final assignmentListProvider = FutureProvider.autoDispose
    .family<AssignmentList, AssignmentSort>((ref, sort) async {
      final records = ref.watch(assignmentRecordsProvider.future);
      final settings = ref.watch(accountSettingsStateProvider).asData?.value;
      return AssignmentOrder.compute(
        await records,
        sort,
        timeZone: settings?.ready == true ? settings!.settings.timeZone : null,
      );
    }, retry: manualRepositoryRetry);
