import '../../../core/state/repository_async.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/personal_data.dart';

/// Replace the source to exercise loading, empty and retry states.
final personalSourceProvider = Provider<Future<PersonalData> Function()>(
  (ref) =>
      () async => samplePersonal,
);
final personalDataProvider = FutureProvider.autoDispose<PersonalData>(
  (ref) => loadRepository(() => ref.watch(personalSourceProvider)()),
  retry: manualRepositoryRetry,
);

/// Progress and the task screen always read the same Personal task collection.
final personalTaskProgressProvider = Provider<AsyncValue<double>>(
  (ref) => ref
      .watch(tasksProvider(TaskMode.personal))
      .whenData(
        (tasks) => tasks.isEmpty
            ? 0.0
            : tasks.where((task) => task.isCompleted).length / tasks.length,
      ),
);
