import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/repository_state_view.dart';

import '../../shared/focus/application/focus_timer_view_model.dart';
import '../../shared/focus/domain/focus_timer.dart';
import '../../shared/focus/presentation/focus_screen.dart';

import '../../shared/tasks/domain/task_mode.dart';

import '../application/personal_focus_providers.dart';

class PersonalFocusScreen extends ConsumerStatefulWidget {
  const PersonalFocusScreen({this.initialTaskId, super.key});
  final String? initialTaskId;
  @override
  ConsumerState<PersonalFocusScreen> createState() => _PersonalFocusState();
}

class _PersonalFocusState extends ConsumerState<PersonalFocusScreen>
    with WidgetsBindingObserver {
  late String _selected = widget.initialTaskId ?? '';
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
    ref.invalidate(personalFocusTasksProvider);
    ref.invalidate(personalFocusHistoryProvider);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void didUpdateWidget(covariant PersonalFocusScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTaskId != widget.initialTaskId) {
      _selected = widget.initialTaskId ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(personalFocusTasksProvider);

    final model = ref.watch(focusTimerViewModelProvider);

    final candidates = (tasks.asData?.value ?? [])
        .where((task) => !task.isCompleted)
        .toList();
    final valid =
        _selected.isEmpty || candidates.any((task) => task.id == _selected);
    return StreamBuilder<FocusTimerState>(
      stream: model?.changes,
      initialData: model?.state,
      builder: (context, _) {
        final timer = model?.state.timer;
        final locked =
            model?.state.busy == true ||
            (timer != null &&
                (timer.status != TimerStatus.finished || timer.pendingRecord));
        return SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(context.tr("Personal task focus")),
                    Text(
                      context.tr(
                        "Choose an open task, then start focus when you are ready. Paused time and breaks do not count toward task focus.",
                      ),
                    ),
                    TextButton(
                      onPressed: _refresh,
                      child: Text(
                        context.tr("Refresh focus tasks and history"),
                      ),
                    ),
                    RepositoryStateView(
                      state: tasks,
                      loadingLabel: context.tr("Loading Personal tasks"),
                      errorMessage: context.tr(
                        "Personal tasks could not be loaded.",
                      ),
                      retryLabel: context.tr("Retry focus tasks"),
                      onRetry: () => ref.invalidate(personalFocusTasksProvider),
                      builder: (_) => Column(
                        children: [
                          DropdownButtonFormField<String>(
                            key: ValueKey((
                              _selected,
                              valid,
                              candidates.map((t) => t.id).join(','),
                            )),
                            initialValue: valid ? _selected : '',
                            isExpanded: true,
                            itemHeight: null,
                            decoration: InputDecoration(
                              labelText: context.tr("Personal task"),
                            ),
                            items: [
                              DropdownMenuItem(
                                value: '',
                                child: Text(context.tr("No linked task")),
                              ),
                              for (final task in candidates)
                                DropdownMenuItem(
                                  value: task.id,
                                  child: Text(task.title),
                                ),
                            ],
                            onChanged: locked
                                ? null
                                : (id) => setState(() => _selected = id!),
                          ),
                          if (!valid)
                            Text(
                              context.tr(
                                "This task is no longer available for a new session. Refresh or choose another task.",
                              ),
                            ),
                          if (candidates.isEmpty)
                            Text(
                              context.tr(
                                "No open Personal tasks. Create or reopen a task to link a focus session.",
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            FocusScreen(
              mode: TaskMode.personal,
              taskId: _selected.isEmpty ? null : _selected,
              canStart:
                  _selected.isEmpty ||
                  (valid && !tasks.isLoading && !tasks.hasError),
            ),
          ],
        );
      },
    );
  }
}
