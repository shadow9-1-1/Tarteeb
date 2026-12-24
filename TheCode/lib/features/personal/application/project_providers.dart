import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/domain/task_repository.dart';
import '../domain/personal_project.dart';

final projectRepositoryProvider = Provider<ModeRepository<ProjectDocument>?>(
  (ref) => ref.watch(persistentTasksEnabledProvider)
      ? ref.watch(planningRepositoriesProvider).projects
      : null,
);

final personalProjectsProvider =
    FutureProvider.autoDispose<List<ProjectDocument>>(
      (ref) => loadRepository(() async {
        final repository = ref.watch(projectRepositoryProvider);
        if (repository == null) return const <ProjectDocument>[];
        final projects = await repository.list(TaskMode.personal);
        if (projects.any((p) => p.metadata.ownerId != repository.ownerId)) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        return List.unmodifiable(projects.where((p) => !p.archived));
      }),
      retry: manualRepositoryRetry,
    );

/// Reuse the dashboard's task snapshot for its preview. The Projects route
/// watches the same list as Personal tasks and refreshes after a move.
final projectGroupsProvider = Provider.autoDispose
    .family<AsyncValue<PersonalProjects>, bool>((ref, dashboard) {
      final state = ref.watch(personalProjectsProvider);
      if (state.hasError) return AsyncError(state.error!, state.stackTrace!);
      final projects = state.asData?.value;
      if (projects == null) return const AsyncLoading();
      final now =
          ref.watch(appNowProvider).asData?.value ??
          ref.read(appClockProvider)();
      final settings = ref.watch(accountSettingsStateProvider).asData?.value;
      final zone = settings?.ready == true ? settings!.settings.timeZone : null;
      if (dashboard && ref.watch(liveDashboardEnabledProvider)) {
        return ref
            .watch(dashboardRecordsProvider(TaskMode.personal))
            .whenData(
              (records) => PersonalProjects(
                projects: projects,
                tasks: records.tasks
                    .where((t) => !t.archived)
                    .map((t) => t.toDomain()),
                now: now,
                zone: zone ?? records.timeZone,
              ),
            );
      }
      if (zone == null && ref.watch(persistentTasksEnabledProvider)) {
        return AsyncError(
          const RepositoryFailure(FailureKind.unknown),
          StackTrace.current,
        );
      }
      return ref
          .watch(tasksProvider(TaskMode.personal))
          .whenData(
            (tasks) => PersonalProjects(
              projects: projects,
              tasks: tasks,
              now: now,
              zone: zone ?? 'UTC',
            ),
          );
    }, retry: manualRepositoryRetry);

final projectActionsProvider = Provider<ProjectActions>((ref) {
  final projects = ref.watch(projectRepositoryProvider);
  if (projects == null) {
    throw const RepositoryFailure(FailureKind.unauthenticated);
  }
  return ProjectActions(
    projects,
    ref.watch(taskRepositoryProvider),
    onProjectsChanged: () {
      if (ref.mounted) ref.invalidate(personalProjectsProvider);
    },
    onTasksChanged: () {
      if (ref.mounted) {
        ref
            .read(planningRevisionProvider(TaskMode.personal).notifier)
            .changed();
      }
    },
  );
}, retry: manualRepositoryRetry);

class ProjectActions {
  ProjectActions(
    this.projects,
    this.tasks, {
    required this.onProjectsChanged,
    required this.onTasksChanged,
  });
  final ModeRepository<ProjectDocument> projects;
  final TaskRepository tasks;
  final void Function() onProjectsChanged, onTasksChanged;

  Future<void> save(ProjectDocument project, {required bool create}) async {
    if (project.metadata.ownerId != projects.ownerId || project.archived) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    try {
      if (create) {
        await projects.create(project);
      } else {
        await projects.update(project);
      }
    } on RepositoryFailure catch (error) {
      if (!error.writeMayHaveCommitted && error.kind != FailureKind.conflict) {
        rethrow;
      }
      ProjectDocument? saved;
      try {
        saved = await projects.fetch(project.metadata.id, TaskMode.personal);
      } catch (_) {
        throw error;
      }
      if (saved == null ||
          saved.archived ||
          saved.title != project.title ||
          saved.group != project.group ||
          saved.description != project.description ||
          saved.startDate != project.startDate ||
          saved.endDate != project.endDate ||
          saved.symbol != project.symbol ||
          saved.metadata.ownerId != projects.ownerId) {
        rethrow;
      }
    }
    onProjectsChanged();
  }

  Future<void> move(Task task, ProjectDocument? destination) async {
    if (task.mode != TaskMode.personal ||
        destination != null &&
            (destination.metadata.ownerId != projects.ownerId ||
                destination.archived)) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    await tasks.setPersonalProject(
      id: task.id,
      expectedProjectId: task.projectId,
      projectId: destination?.metadata.id,
    );
    onTasksChanged();
  }
}
