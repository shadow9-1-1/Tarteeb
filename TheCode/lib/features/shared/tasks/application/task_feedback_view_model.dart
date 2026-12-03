import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/task_mode.dart';
import 'task_providers.dart';

final taskFeedbackProvider =
    NotifierProvider.family<TaskFeedbackViewModel, String?, TaskMode>(
      TaskFeedbackViewModel.new,
    );

/// Navigation retains a mode's confirmation; replacing the owner-bound
/// repository clears it. Ephemeral feedback is never persisted as user data.
class TaskFeedbackViewModel extends Notifier<String?> {
  TaskFeedbackViewModel(this.mode);
  final TaskMode mode;

  @override
  String? build() {
    // Watching the repository also resets feedback on sign-out or account change.
    // A signed-out repository can throw; there is no confirmation in that state.
    try {
      ref.watch(taskRepositoryProvider);
    } catch (_) {
      return null;
    }
    return null;
  }

  void show(String message) => state = message;
  void clear() => state = null;
}
