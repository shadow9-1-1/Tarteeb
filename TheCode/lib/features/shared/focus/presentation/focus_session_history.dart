import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/repository_state_view.dart';
import '../../calendar/domain/calendar.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/application/task_providers.dart';
import '../../tasks/presentation/task_navigation.dart';
import '../application/focus_session_records.dart';

/// Shared mode-scoped history for linked and unlinked focus. Breaks never enter
/// this repository. Times use the account zone; stored instants remain UTC.
class FocusSessionHistory extends ConsumerWidget {
  const FocusSessionHistory({required this.mode, super.key});
  final TaskMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = focusSessionHistoryProvider(mode);
    final history = ref.watch(provider);
    final tasks =
        history.asData?.value.any((entry) => entry.taskId != null) == true
        ? ref.watch(tasksProvider(mode)).asData?.value
        : null;
    final settings = ref.watch(accountSettingsStateProvider).asData?.value;
    final zone = settings?.ready == true ? settings!.settings.timeZone : 'UTC';
    String stamp(DateTime value) => CalendarCalculator.local(
      value,
      zone,
    ).toIso8601String().substring(0, 19).replaceFirst('T', ' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Saved focus sessions',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        TextButton(
          onPressed: () => ref.invalidate(provider),
          child: const Text('Refresh focus history'),
        ),
        RepositoryStateView(
          state: history,
          loadingLabel: 'Loading focus history',
          errorMessage: 'Focus history could not be loaded.',
          retryLabel: 'Retry focus history',
          onRetry: () => ref.invalidate(provider),
          builder: (entries) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (entries.isEmpty) const Text('No saved focus sessions yet.'),
              for (final entry in entries.take(20))
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          entry.courseId != null
                              ? (entry.studySessionId == null
                                    ? 'Course focus'
                                    : 'Study session')
                              : entry.taskId == null
                              ? 'Unlinked focus'
                              : tasks
                                        ?.where(
                                          (task) => task.id == entry.taskId,
                                        )
                                        .firstOrNull
                                        ?.title ??
                                    'Linked ${mode == TaskMode.campus ? 'Campus' : 'Personal'} task',
                        ),
                        Text(
                          '${entry.durationSeconds ~/ 60}m ${entry.durationSeconds % 60}s focused',
                        ),
                        Text('Started ${stamp(entry.startedAt)} · $zone'),
                        Text('Ended ${stamp(entry.endedAt)} · $zone'),
                        if (entry.courseId != null && mode == TaskMode.campus)
                          TextButton(
                            onPressed: () => context.go(
                              '/campus/courses/${Uri.encodeComponent(entry.courseId!)}',
                            ),
                            child: const Text('Open linked course'),
                          ),
                        if (entry.taskId != null)
                          TextButton(
                            onPressed: () => context.go(
                              TaskNavigation.detail(mode, entry.taskId!),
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
    );
  }
}
