import '../../../core/domain/repository_failure.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/habit_completion.dart';

class InMemoryHabitCompletionRepository implements HabitCompletionRepository {
  InMemoryHabitCompletionRepository(this.habits);
  final ModeRepository<HabitDocument> habits;
  final _logs = <(String, String), HabitCompletion>{};
  @override
  String get ownerId => habits.ownerId;
  @override
  Future<List<HabitCompletion>> list(String habitId) async =>
      List.unmodifiable(_logs.values.where((log) => log.habitId == habitId));
  @override
  Future<void> setCompleted(
    HabitDocument habit,
    String date,
    bool completed, {
    required DateTime now,
  }) async {
    if (habit.metadata.ownerId != ownerId) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final current = await habits.fetch(habit.metadata.id, TaskMode.personal);
    if (current == null) throw const RepositoryFailure(FailureKind.notFound);
    if (current.metadata.updatedAt != habit.metadata.updatedAt) {
      throw const RepositoryFailure(FailureKind.conflict);
    }
    if (current.archived ||
        (completed && HabitProgress.dateError(current, date, now) != null)) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
    HabitCompletion(
      ownerId: ownerId,
      habitId: habit.metadata.id,
      date: date,
      timeZone: habit.timeZone,
      completed: completed,
    );
    final key = (habit.metadata.id, date);
    final old = _logs[key];
    if (old?.completed == completed || (!completed && old == null)) return;
    _logs[key] = HabitCompletion(
      ownerId: ownerId,
      habitId: habit.metadata.id,
      date: date,
      timeZone: old?.timeZone ?? habit.timeZone,
      completed: completed,
    );
  }
}
