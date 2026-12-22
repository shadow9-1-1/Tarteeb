import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/domain/dashboard.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_navigation.dart';
import '../application/assignment_list_providers.dart';
import '../domain/assignment_order.dart';

class AssignmentListScreen extends ConsumerStatefulWidget {
  const AssignmentListScreen({this.sort = AssignmentSort.dueDate, super.key});
  final AssignmentSort sort;
  @override
  ConsumerState<AssignmentListScreen> createState() =>
      _AssignmentListScreenState();
}

class _AssignmentListScreenState extends ConsumerState<AssignmentListScreen>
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() => ref.invalidate(assignmentRecordsProvider);
  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(persistentTasksEnabledProvider)) {
      return SliverToBoxAdapter(
        child: AppEmptyState(
          title: context.tr("Assignments need a signed-in workspace"),
          message: context.tr(
            "Course-linked assignments are available in the Firebase Campus workspace.",
          ),
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: () => context.go('/campus/tasks'),
                      icon: const Icon(Icons.arrow_back),
                      label: Text(context.tr("Campus tasks")),
                    ),
                    OutlinedButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: Text(context.tr("Refresh")),
                    ),
                    FilledButton.icon(
                      onPressed: () => _open('/campus/assignments/new'),
                      icon: const Icon(Icons.add),
                      label: Text(context.tr("New assignment")),
                    ),
                  ],
                ),
                Semantics(
                  header: true,
                  child: Text(
                    context.tr("Campus assignments"),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                Text(context.tr("All statuses · Course-linked assignments")),
                const SizedBox(height: 16),
                DropdownButtonFormField<AssignmentSort>(
                  key: ValueKey(widget.sort),
                  initialValue: widget.sort,
                  isExpanded: true,
                  itemHeight: null,
                  decoration: InputDecoration(
                    labelText: context.tr("Sort assignments by"),
                  ),
                  items: [
                    for (final sort in AssignmentSort.values)
                      DropdownMenuItem(
                        value: sort,
                        child: Text(context.tr(sort.label)),
                      ),
                  ],
                  onChanged: (sort) {
                    if (sort != null) context.go(sort.location);
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  widget.sort == AssignmentSort.dueDate
                      ? context.tr(
                          "Earliest due first, then course. No due date comes last.",
                        )
                      : context.tr(
                          "Course code and term, then earliest due date within each course.",
                        ),
                ),
              ],
            ),
          ),
        ),
        RepositoryStateView(
          state: ref.watch(assignmentListProvider(widget.sort)),
          sliver: true,
          loadingLabel: context.tr("Loading assignments"),
          errorMessage: context.tr(
            "Assignments could not be loaded. Please retry.",
          ),
          onRetry: _refresh,
          isEmpty: (list) => list.entries.isEmpty,
          empty: AppEmptyState(
            title: context.tr("No assignments yet"),
            message: context.tr(
              "Create a course-linked assignment to see it here.",
            ),
          ),
          builder: (list) => SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            sliver: SliverList.separated(
              itemCount: list.entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final entry = list.entries[index], task = entry.task;
                final local = task.dueAt == null
                    ? null
                    : DashboardCalculator.local(task.dueAt!, list.timeZone);
                final due = task.dueDate != null
                    ? context.tr("Due {0} · All day", [
                        context.displayDate(task.dueDate),
                      ])
                    : local == null
                    ? context.tr("No due date")
                    : context.tr("Due {0} {1}:{2} · {3}", [
                        context.displayDate(DashboardCalculator.dateKey(local)),
                        local.hour.toString().padLeft(2, '0'),
                        local.minute.toString().padLeft(2, '0'),
                        list.timeZone,
                      ]);
                return Card(
                  key: ValueKey('assignment-row-${task.metadata.id}'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          task.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(entry.courseLabel),
                        Text(due),
                        if (task.checklist.items.isNotEmpty)
                          Text(
                            context.feedback(task.checklist.subtaskProgress),
                          ),
                        Text(
                          context.tr("{0} · {1} priority", [
                            context.tr(task.status.label),
                            context.tr(task.priority.label),
                          ]),
                        ),
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            TextButton(
                              onPressed: () => _open(
                                TaskNavigation.detail(
                                  TaskMode.campus,
                                  task.metadata.id,
                                ),
                              ),
                              child: Text(context.tr("Open assignment")),
                            ),
                            if (entry.course != null)
                              TextButton(
                                onPressed: () => _open(
                                  '/campus/courses/${Uri.encodeComponent(task.courseId!)}',
                                ),
                                child: Text(context.tr("Open course")),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
