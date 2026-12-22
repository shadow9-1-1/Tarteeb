import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_navigation.dart';
import '../application/project_providers.dart';
import 'project_dialog.dart';

class ProjectsButton extends StatelessWidget {
  const ProjectsButton({super.key});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => context.go('/personal/projects'),
    icon: const Icon(Icons.folder_outlined),
    label: const Text('Projects'),
  );
}

class ProjectPreview extends ConsumerWidget {
  const ProjectPreview({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(personalProjectsProvider).asData?.value.isNotEmpty != true) {
      return const SizedBox.shrink();
    }
    final data = ref.watch(projectGroupsProvider(true)).asData?.value;
    if (data == null) return const SizedBox.shrink();
    final projects = data.groups.where((g) => g.project != null).toList()
      ..sort((a, b) {
        final order = b.overdue.compareTo(a.overdue);
        return order != 0 ? order : a.title.compareTo(b.title);
      });
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () => context.go('/personal/projects'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Project overview',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final group in projects.take(3)) ...[
                const SizedBox(height: 12),
                Text(
                  group.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(group.summary),
              ],
              if (projects.length > 3)
                Text('View all ${projects.length} projects'),
            ],
          ),
        ),
      ),
    );
  }
}

class TaskProjectControl extends ConsumerWidget {
  const TaskProjectControl({
    required this.task,
    required this.enabled,
    super.key,
  });
  final Task task;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(personalProjectsProvider);
    if (state.hasError) return const ProjectsButton();
    final projects = state.asData?.value;
    if (projects == null || (projects.isEmpty && task.projectId == null)) {
      return const SizedBox.shrink();
    }
    final project = projects
        .where((p) => p.metadata.id == task.projectId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (task.projectId != null)
          Text(
            project == null
                ? 'Project unavailable'
                : 'Project · ${project.title}',
          ),
        _AssignButton(task: task, enabled: enabled),
      ],
    );
  }
}

class _AssignButton extends ConsumerWidget {
  const _AssignButton({required this.task, this.enabled = true});
  final Task task;
  final bool enabled;
  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton.icon(
    key: ValueKey('assign-${task.id}'),
    onPressed: enabled
        ? () => showProjectDialog(context, ref, task: task)
        : null,
    icon: const Icon(Icons.drive_file_move_outlined),
    label: Text(task.projectId == null ? 'Assign project' : 'Change project'),
  );
}

class PersonalProjectsScreen extends ConsumerStatefulWidget {
  const PersonalProjectsScreen({super.key});
  @override
  ConsumerState<PersonalProjectsScreen> createState() => _ProjectsState();
}

class _ProjectsState extends ConsumerState<PersonalProjectsScreen> {
  late final AppLifecycleListener _lifecycle;
  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _refresh() {
    ref.invalidate(personalProjectsProvider);
    ref.invalidate(tasksProvider(TaskMode.personal));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(projectGroupsProvider(false));
    final theme = Theme.of(context);
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: () => context.go('/personal'),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Personal dashboard'),
              ),
              Semantics(
                header: true,
                child: Text(
                  'Personal projects',
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed:
                        state.asData == null ||
                            ref.watch(projectRepositoryProvider) == null
                        ? null
                        : () => showProjectDialog(context, ref),
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: const Text('Add project'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/personal/tasks/new'),
                    icon: const Icon(Icons.add_task),
                    label: const Text('New task'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh projects'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        RepositoryStateView(
          sliver: true,
          state: state,
          loadingLabel: 'Loading projects',
          errorMessage: 'Could not load projects and tasks. Please retry.',
          retryLabel: 'Retry projects',
          onRetry: _refresh,
          builder: (data) {
            final hasProjects = data.groups.any(
              (group) => group.project != null,
            );
            return SliverMainAxisGroup(
              slivers: [
                if (!hasProjects)
                  sectionBox(
                    const Text(
                      'No projects yet. Add a project, then assign your Personal tasks.',
                    ),
                  ),
                if (data.groups.every((group) => group.tasks.isEmpty))
                  sectionBox(
                    const Text('Create a task to start grouping your work.'),
                  ),
                for (final group in data.groups) ...[
                  sectionBox(
                    Card(
                      color: theme.colorScheme.secondaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                group.title,
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            Text(group.summary),
                            if (group.project case final project?)
                              TextButton.icon(
                                onPressed: () => showProjectDialog(
                                  context,
                                  ref,
                                  project: project,
                                ),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Rename project'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  LazySectionRows(
                    count: group.tasks.length,
                    builder: (_, i) {
                      final task = group.tasks[i];
                      final day = data.dueDay(task);
                      return Card(
                        key: ValueKey('project-task-${task.id}'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(task.title),
                                subtitle: Text(
                                  [
                                    task.status.label,
                                    if (day != null) 'Due $day',
                                    if (data.isOverdue(task)) 'Overdue',
                                    if (task.projectId != null &&
                                        group.project == null)
                                      'Project unavailable',
                                  ].join(' · '),
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => context.go(
                                  TaskNavigation.detail(
                                    TaskMode.personal,
                                    task.id,
                                  ),
                                ),
                              ),
                              if (hasProjects || task.projectId != null)
                                _AssignButton(task: task),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  sectionBox(const SizedBox(height: 16)),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}
