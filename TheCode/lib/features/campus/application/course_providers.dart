import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_mode.dart';

/// Server-backed, owner-scoped Campus queries. Only active direct links are
/// counted; archiving retains every link, including already archived records.
final courseLinksProvider = FutureProvider.autoDispose
    .family<List<PlanningDocument>, String>(
      (ref, id) => loadRepository(() async {
        final repositories = ref.watch(planningRepositoriesProvider);
        final records = await Future.wait([
          repositories.tasks.list(TaskMode.campus),
          repositories.meetings.list(TaskMode.campus),
          repositories.focus.list(TaskMode.campus),
          repositories.calendar.list(TaskMode.campus),
        ]);
        return List.unmodifiable(
          records
              .expand((items) => items)
              .where(
                (record) => record.links.any(
                  (link) => link.kind == DocumentKind.course && link.id == id,
                ),
              ),
        );
      }),
      retry: manualRepositoryRetry,
    );
