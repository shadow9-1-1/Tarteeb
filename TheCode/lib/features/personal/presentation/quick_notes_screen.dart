import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_navigation.dart';
import '../application/quick_note_providers.dart';
import 'quick_note_dialog.dart';

class QuickNotesButton extends ConsumerWidget {
  const QuickNotesButton({this.taskId, this.enabled = true, super.key});
  final String? taskId;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(quickNoteRepositoryProvider) == null) {
      return const SizedBox.shrink();
    }
    final path = Uri(
      path: '/personal/notes',
      queryParameters: taskId == null ? null : {'task': taskId},
    ).toString();
    return OutlinedButton.icon(
      icon: const Icon(Icons.sticky_note_2_outlined),
      label: Text(taskId == null ? 'Quick notes' : 'Notes for this task'),
      onPressed: enabled ? () => context.push(path) : null,
    );
  }
}

class QuickNotePreview extends ConsumerWidget {
  const QuickNotePreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(quickNoteRepositoryProvider) == null) {
      return const SizedBox.shrink();
    }
    final notes = ref.watch(quickNotesProvider).asData?.value;
    if (notes == null || notes.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () => context.push('/personal/notes'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Recent notes',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final note in notes.take(2)) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      note.taskId == null ? Icons.notes : Icons.link,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        note.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class QuickNotesScreen extends ConsumerStatefulWidget {
  const QuickNotesScreen({this.taskId, super.key});
  final String? taskId;
  @override
  ConsumerState<QuickNotesScreen> createState() => _QuickNotesScreenState();
}

class _QuickNotesScreenState extends ConsumerState<QuickNotesScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _refresh() {
    ref.invalidate(quickNotesProvider);
    ref.invalidate(tasksProvider(TaskMode.personal));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final taskId = widget.taskId;
    final tasks = ref.watch(tasksProvider(TaskMode.personal));
    final titles = {
      for (final t in tasks.asData?.value ?? const <Task>[])
        if (t.mode == TaskMode.personal) t.id: t.title,
    };
    final settings = ref.watch(accountSettingsStateProvider).asData?.value;
    final zone = settings?.ready == true ? settings!.settings.timeZone : 'UTC';
    final theme = Theme.of(context);
    final notes = ref.watch(quickNotesProvider);
    final repository = ref.watch(quickNoteRepositoryProvider);
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Quick notes', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                taskId == null
                    ? 'Keep a thought on its own or link it to a Personal task.'
                    : titles[taskId] ??
                          (tasks.isLoading
                              ? 'Loading task…'
                              : 'Task unavailable'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('New note'),
                    onPressed:
                        repository == null ||
                            taskId != null && !titles.containsKey(taskId)
                        ? null
                        : () => showQuickNoteDialog(
                            context,
                            repository,
                            taskId: taskId,
                          ),
                  ),
                  if (taskId != null)
                    TextButton(
                      onPressed: () => context.go('/personal/notes'),
                      child: const Text('All notes'),
                    ),
                  TextButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh notes'),
                  ),
                ],
              ),
              if (tasks.hasError)
                const Text('Could not load tasks. Refresh to try again.'),
              const SizedBox(height: 16),
            ],
          ),
        ),
        RepositoryStateView(
          sliver: true,
          state: notes,
          loadingLabel: 'Loading notes',
          errorMessage: 'Could not load your notes.',
          onRetry: _refresh,
          builder: (all) {
            final visible = taskId == null
                ? all
                : all.where((n) => n.taskId == taskId).toList();
            if (visible.isEmpty) {
              return sectionBox(
                AppEmptyState(
                  title: taskId == null
                      ? 'No quick notes yet'
                      : 'No notes for this task',
                  message: taskId != null && !titles.containsKey(taskId)
                      ? 'Open All notes to write an independent note.'
                      : 'Select New note to write your first note.',
                ),
              );
            }
            return LazySectionRows(
              count: visible.length,
              builder: (context, index) {
                final note = visible[index];
                final title = titles[note.taskId];
                return Card(
                  key: ValueKey(note.metadata.id),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _stamp(note, zone),
                          style: theme.textTheme.labelMedium,
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          note.body,
                          style: theme.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (note.taskId == null)
                              const Text('Independent note')
                            else if (title == null)
                              Text(
                                tasks.isLoading
                                    ? 'Loading task…'
                                    : 'Linked task unavailable',
                              )
                            else
                              TextButton.icon(
                                onPressed: () => context.push(
                                  TaskNavigation.detail(
                                    TaskMode.personal,
                                    note.taskId!,
                                  ),
                                ),
                                icon: const Icon(Icons.link),
                                label: Text(title),
                              ),
                            TextButton(
                              onPressed: repository == null
                                  ? null
                                  : () => showQuickNoteDialog(
                                      context,
                                      repository,
                                      note: note,
                                      taskId: taskId,
                                    ),
                              child: const Text('Edit note'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  String _stamp(QuickNoteDocument note, String zone) {
    final instant = note.metadata.updatedAt!;
    final local = CalendarCalculator.local(instant, zone);
    final label = instant == note.metadata.createdAt ? 'Created' : 'Updated';
    return '$label ${local.toIso8601String().substring(0, 16).replaceFirst('T', ' ')} · $zone';
  }
}
