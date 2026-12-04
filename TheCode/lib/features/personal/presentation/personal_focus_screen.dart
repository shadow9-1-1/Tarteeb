import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/repository_state_view.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/focus/application/focus_timer_view_model.dart';
import '../../shared/focus/domain/focus_timer.dart';
import '../../shared/focus/presentation/focus_screen.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_navigation.dart';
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
    final history = ref.watch(personalFocusHistoryProvider);
    final model = ref.watch(focusTimerViewModelProvider);
    final settings = ref.watch(accountSettingsStateProvider).asData?.value;
    final zone = settings?.ready == true ? settings!.settings.timeZone : 'UTC';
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
                    const Text('Personal task focus'),
                    const Text(
                      'Choose an open task, then start focus when you are ready. Paused time and breaks do not count toward task focus.',
                    ),
                    TextButton(
                      onPressed: _refresh,
                      child: const Text('Refresh focus tasks and history'),
                    ),
                    RepositoryStateView(
                      state: tasks,
                      loadingLabel: 'Loading Personal tasks',
                      errorMessage: 'Personal tasks could not be loaded.',
                      retryLabel: 'Retry focus tasks',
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
                            decoration: const InputDecoration(
                              labelText: 'Personal task',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('No linked task'),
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
                            const Text(
                              'This task is no longer available for a new session. Refresh or choose another task.',
                            ),
                          if (candidates.isEmpty)
                            const Text(
                              'No open Personal tasks. Create or reopen a task to link a focus session.',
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
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Saved task focus sessions',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    RepositoryStateView(
                      state: history,
                      loadingLabel: 'Loading focus history',
                      errorMessage: 'Focus history could not be loaded.',
                      retryLabel: 'Retry focus history',
                      onRetry: () =>
                          ref.invalidate(personalFocusHistoryProvider),
                      builder: (entries) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (entries.isEmpty)
                            const Text('No saved task focus sessions yet.'),
                          for (final entry in entries.take(20))
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      (tasks.asData?.value ?? [])
                                              .where(
                                                (t) => t.id == entry.taskId,
                                              )
                                              .firstOrNull
                                              ?.title ??
                                          'Linked Personal task',
                                    ),
                                    Text(
                                      '${entry.durationSeconds ~/ 60}m ${entry.durationSeconds % 60}s focused',
                                    ),
                                    Text(
                                      'Ended ${CalendarCalculator.local(entry.endedAt, zone).toIso8601String().substring(0, 16).replaceFirst('T', ' ')} · $zone',
                                    ),
                                    TextButton(
                                      onPressed: () => context.go(
                                        TaskNavigation.detail(
                                          TaskMode.personal,
                                          entry.taskId!,
                                        ),
                                      ),
                                      child: const Text('Open linked task'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (entries.length > 20)
                            const Text('Showing the 20 most recent sessions.'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
