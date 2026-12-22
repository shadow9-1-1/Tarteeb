import '../domain/task_mode.dart';

/// Feature-local locations keep presentation independent from app composition.
abstract final class TaskNavigation {
  static String list(TaskMode mode) => '/${mode.name}/tasks';
  static String orderSegment(TaskMode mode) =>
      mode == TaskMode.personal ? 'suggested-order' : 'task-order';
  static String order(TaskMode mode) => '/${mode.name}/${orderSegment(mode)}';
  static String create(TaskMode mode) => '${list(mode)}/new';
  static String detail(TaskMode mode, String id) =>
      '${list(mode)}/${Uri.encodeComponent(id)}';
  static String edit(TaskMode mode, String id) => '${detail(mode, id)}/edit';
  static String label(TaskMode mode) =>
      mode == TaskMode.campus ? 'Campus' : 'Personal';
}
