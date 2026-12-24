import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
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
    label: Text(context.tr("Projects")),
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
                context.tr("Project overview"),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final group in projects.take(3)) ...[
                const SizedBox(height: 12),
                Text(
                  group.project?.title ?? context.tr('Unassigned tasks'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(context.feedback(group.summary)),
              ],
              if (projects.length > 3)
                Text(context.tr("View all {0} projects", [projects.length])),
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
                ? context.tr("Project unavailable")
                : context.tr("Project · {0}", [project.title]),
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
    label: Text(
      task.projectId == null
          ? context.tr("Assign project")
          : context.tr("Change project"),
    ),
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
              Row(
                children: [
                  IconButton(
                    tooltip: context.tr("Home"),
                    onPressed: () => context.go('/personal'),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Expanded(
                    child: Text(
                      context.tr("Projects"),
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr("Refresh projects"),
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed:
                      state.asData == null ||
                          ref.watch(projectRepositoryProvider) == null
                      ? null
                      : () => showProjectDialog(context, ref),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.tr("Add project")),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        RepositoryStateView(
          sliver: true,
          state: state,
          loadingLabel: context.tr("Loading projects"),
          errorMessage: context.tr(
            "Could not load projects and tasks. Please retry.",
          ),
          retryLabel: context.tr("Retry projects"),
          onRetry: _refresh,
          builder: (data) {
            final hasProjects = data.groups.any(
              (group) => group.project != null,
            );
            return SliverMainAxisGroup(
              slivers: [
                if (!hasProjects)
                  sectionBox(
                    Text(
                      context.tr(
                        "No projects yet. Add a project, then assign your tasks.",
                      ),
                    ),
                  ),
                if (data.groups.every((group) => group.tasks.isEmpty))
                  sectionBox(
                    Text(
                      context.tr("Create a task to start grouping your work."),
                    ),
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
                                group.project?.title ??
                                    context.tr('Unassigned tasks'),
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            if (group.project case final item?) ...[
                              const SizedBox(height: 6),
                              if (item.group != null)
                                Text(
                                  context.tr(item.group!),
                                  style: theme.textTheme.labelMedium!.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              if (item.description?.isNotEmpty == true)
                                Text(
                                  item.description!,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              if (item.startDate != null ||
                                  item.endDate != null)
                                Text(
                                  [
                                    if (item.startDate != null)
                                      context.displayDate(item.startDate),
                                    if (item.endDate != null)
                                      context.displayDate(item.endDate),
                                  ].join(' – '),
                                ),
                              const SizedBox(height: 8),
                            ],
                            Text(context.feedback(group.summary)),
                            if (group.project case final project?)
                              TextButton.icon(
                                onPressed: () => showProjectDialog(
                                  context,
                                  ref,
                                  project: project,
                                ),
                                icon: const Icon(Icons.edit_outlined),
                                label: Text(context.tr("Edit Project")),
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
                                    context.tr(task.status.label),
                                    if (day != null)
                                      context.tr("Due {0}", [
                                        context.displayDate(day),
                                      ]),
                                    if (data.isOverdue(task))
                                      context.tr("Overdue"),
                                    if (task.projectId != null &&
                                        group.project == null)
                                      context.tr("Project unavailable"),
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
