import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/tasks/application/task_feedback_view_model.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  test(
    'feedback is mode scoped, dismissible and reset with the owner repository',
    () async {
      final container = ProviderContainer(
        overrides: [
          taskRepositoryProvider.overrideWithValue(InMemoryTaskRepository([])),
        ],
      );
      addTearDown(container.dispose);
      final campus = taskFeedbackProvider(TaskMode.campus);
      final personal = taskFeedbackProvider(TaskMode.personal);
      container.listen(campus, (_, _) {});
      container.listen(personal, (_, _) {});
      container.read(campus.notifier).show('Task created.');
      expect(container.read(campus), 'Task created.');
      expect(container.read(personal), isNull);
      container.read(personal.notifier).show('Task deleted.');
      container.read(campus.notifier).clear();
      expect(container.read(campus), isNull);
      expect(container.read(personal), 'Task deleted.');
      container.updateOverrides([
        taskRepositoryProvider.overrideWithValue(InMemoryTaskRepository([])),
      ]);
      await container.pump();
      expect(container.read(campus), isNull);
      expect(container.read(personal), isNull);
    },
  );

  test(
    'session expiry clears confirmation without exposing a provider error',
    () async {
      var signedIn = true;
      final container = ProviderContainer(
        overrides: [
          taskRepositoryProvider.overrideWith((ref) {
            if (!signedIn) {
              throw const RepositoryFailure(FailureKind.unauthenticated);
            }
            return InMemoryTaskRepository([]);
          }),
        ],
      );
      addTearDown(container.dispose);
      final provider = taskFeedbackProvider(TaskMode.campus);
      container.listen(provider, (_, _) {});
      container.read(provider.notifier).show('Task updated.');
      signedIn = false;
      container.invalidate(taskRepositoryProvider);
      await container.pump();
      expect(container.read(provider), isNull);
    },
  );
}
