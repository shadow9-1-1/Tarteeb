import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/gpa.dart';

final gpaProvider = FutureProvider.autoDispose<GpaEstimate>((ref) {
  ref.watch(planningRevisionProvider(TaskMode.campus));
  return loadRepository(() async {
    final r = ref.watch(planningRepositoriesProvider);
    if (r.profile.ownerId != r.courses.ownerId) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final data = await Future.wait<Object?>([
      r.profile.fetch(),
      r.courses.list(TaskMode.campus),
    ]);
    final profile = data.first as UserDocument?;
    if (profile == null) throw const RepositoryFailure(FailureKind.notFound);
    if (profile.metadata.ownerId != r.profile.ownerId) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    return GpaEstimate.calculate(profile, data.last as List<CourseDocument>);
  });
}, retry: manualRepositoryRetry);
