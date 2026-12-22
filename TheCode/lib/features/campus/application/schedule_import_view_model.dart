import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/university_schedule.dart';

final scheduleImportRepositoryProvider =
    Provider.autoDispose<ScheduleImportRepository?>((ref) => null);
final scheduleImportProvider =
    NotifierProvider.autoDispose<ScheduleImportViewModel, ScheduleImportState>(
      ScheduleImportViewModel.new,
    );

enum ImportStep { select, reading, review, saving, done }

class ScheduleImportState {
  const ScheduleImportState(
    this.step, {
    this.schedule,
    this.problem,
    this.added = 0,
  });
  final ImportStep step;
  final UniversitySchedule? schedule;
  final ScheduleProblem? problem;
  final int added;
  bool get busy => step == ImportStep.reading || step == ImportStep.saving;
}

class ScheduleImportViewModel extends Notifier<ScheduleImportState> {
  int _generation = 0;
  @override
  ScheduleImportState build() {
    ref.watch(scheduleImportRepositoryProvider);
    ref.onDispose(() => _generation++);
    return const ScheduleImportState(ImportStep.select);
  }

  void reset() {
    if (!state.busy) state = const ScheduleImportState(ImportStep.select);
  }

  Future<void> choose(String term) async {
    if (state.step != ImportStep.select ||
        term.trim().isEmpty ||
        term.trim().length > 80) {
      return;
    }
    final repository = ref.read(scheduleImportRepositoryProvider);
    final generation = _generation;
    state = const ScheduleImportState(ImportStep.reading);
    try {
      if (repository == null || !repository.isCurrent) {
        throw ScheduleProblem.access;
      }
      final schedule = await repository.choose(term.trim());
      if (generation != _generation) return;
      if (!repository.isCurrent) throw ScheduleProblem.access;
      state = schedule == null
          ? const ScheduleImportState(ImportStep.select)
          : ScheduleImportState(ImportStep.review, schedule: schedule);
    } catch (error) {
      if (generation != _generation) return;
      state = ScheduleImportState(
        ImportStep.select,
        problem: error is ScheduleProblem ? error : ScheduleProblem.picker,
      );
    }
  }

  Future<void> save() async {
    if (state.step != ImportStep.review) return;
    final schedule = state.schedule!;
    final repository = ref.read(scheduleImportRepositoryProvider);
    final generation = _generation;
    state = ScheduleImportState(ImportStep.saving, schedule: schedule);
    try {
      if (repository == null || !repository.isCurrent) {
        throw ScheduleProblem.access;
      }
      final added = await repository.save(schedule);
      if (generation != _generation) return;
      if (!repository.isCurrent) throw ScheduleProblem.access;
      const mode = TaskMode.campus;
      ref.invalidate(courses.list(mode));
      ref.invalidate(meetings.list(mode));
      ref.read(planningRevisionProvider(mode).notifier).changed();
      state = ScheduleImportState(
        ImportStep.done,
        schedule: schedule,
        added: added,
      );
    } catch (error) {
      if (generation != _generation) return;
      final problem = repository?.isCurrent != true
          ? ScheduleProblem.access
          : error is ScheduleProblem
          ? error
          : ScheduleProblem.save;
      state = problem == ScheduleProblem.save
          ? ScheduleImportState(
              ImportStep.review,
              schedule: schedule,
              problem: problem,
            )
          : ScheduleImportState(ImportStep.select, problem: problem);
    }
  }
}
