import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/shared/registration/application/registration_view_model.dart';
import '../features/shared/tasks/data/in_memory_task_repository.dart';
import '../features/shared/tasks/domain/task_repository.dart';

/// Task persistence is a separate feature. Until it is connected, discard
/// transient workspace tasks on every account boundary to prevent data leakage.
TaskRepository composeSessionTaskRepository(Ref ref) {
  final repository = ref.watch(registrationRepositoryProvider)!;
  final subscription = repository.sessionChanges.listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(subscription.cancel);
  return InMemoryTaskRepository([]);
}
