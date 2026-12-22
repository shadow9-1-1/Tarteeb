import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/focus/domain/focus_timer.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/domain/task_mode.dart';

/// A route supplies only a plan ID. Recheck course and duration at Start.
Future<FocusStudyLink?> resolveStudyFocus(
  PlanningRepositories repositories,
  String owner,
  String id,
) async {
  validateDocumentId(id);
  if (repositories.calendar.ownerId != owner ||
      repositories.courses.ownerId != owner) {
    throw const RepositoryFailure(FailureKind.forbidden);
  }
  final plan = await repositories.calendar.fetch(id, TaskMode.campus);
  if (plan == null || !plan.isStudySession || plan.archived) return null;
  if (plan.metadata.ownerId != owner || plan.metadata.id != id) {
    throw const RepositoryFailure(FailureKind.forbidden);
  }
  final course = await repositories.courses.fetch(
    plan.sourceId!,
    TaskMode.campus,
  );
  if (course == null || course.archived) return null;
  if (course.metadata.ownerId != owner || course.metadata.id != plan.sourceId) {
    throw const RepositoryFailure(FailureKind.forbidden);
  }
  return FocusStudyLink(
    id: id,
    courseId: course.metadata.id,
    minutes: plan.durationMinutes!,
    courseLabel: '${course.code} · ${course.title} · ${course.term}',
  );
}

final studyFocusProvider = FutureProvider.autoDispose
    .family<FocusStudyLink?, String>((ref, id) {
      ref.watch(planningRevisionProvider(TaskMode.campus));
      return loadRepository(() {
        final repositories = ref.watch(planningRepositoriesProvider);
        return resolveStudyFocus(
          repositories,
          repositories.profile.ownerId,
          id,
        );
      });
    }, retry: manualRepositoryRetry);
