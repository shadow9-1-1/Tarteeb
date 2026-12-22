import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_mode.dart';

final courseResources = ModeRepositoryProviders<CourseResourceDocument>(
  (r) => r.courseResources,
);

typedef CourseMaterials = ({
  CourseDocument course,
  List<CourseResourceDocument> items,
});

final courseMaterialsProvider = FutureProvider.autoDispose
    .family<CourseMaterials?, String>((ref, id) {
      ref.watch(planningRevisionProvider(TaskMode.campus));
      return loadRepository(() async {
        final repos = ref.watch(planningRepositoriesProvider);
        final course = await repos.courses.fetch(id, TaskMode.campus);
        if (course == null || course.archived) return null;
        final owner = repos.courses.ownerId;
        if (course.metadata.id != id ||
            course.metadata.ownerId != owner ||
            repos.courseResources.ownerId != owner) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        final items = await repos.courseResources.forCourse(id);
        if (items.any(
          (item) =>
              item.courseId != id ||
              item.metadata.ownerId != owner ||
              item.archived,
        )) {
          throw const RepositoryFailure(FailureKind.invalidData);
        }
        final sorted = items.toList()
          ..sort((a, b) {
            final order = (b.metadata.createdAt?.microsecondsSinceEpoch ?? 0)
                .compareTo(a.metadata.createdAt?.microsecondsSinceEpoch ?? 0);
            return order == 0 ? a.metadata.id.compareTo(b.metadata.id) : order;
          });
        return (
          course: course,
          items: List<CourseResourceDocument>.unmodifiable(sorted),
        );
      });
    }, retry: manualRepositoryRetry);

final openResourceLinkProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);
