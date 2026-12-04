import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/calendar/application/calendar_view_model.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/reminders/application/reminder_controller.dart';
import '../../shared/reminders/presentation/reminder_control.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/campus_reminder_providers.dart';
import '../domain/campus_reminders.dart';

class CampusRemindersScreen extends ConsumerStatefulWidget {
  const CampusRemindersScreen({super.key});
  @override
  ConsumerState<CampusRemindersScreen> createState() =>
      _CampusRemindersScreenState();
}

class _CampusRemindersScreenState extends ConsumerState<CampusRemindersScreen>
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

  void _refresh() {
    ref.invalidate(calendarRecordsProvider(TaskMode.campus));
    unawaited(ref.read(reminderControllerProvider)?.refresh());
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(persistentTasksEnabledProvider)) {
      return const SliverToBoxAdapter(
        child: AppEmptyState(
          title: 'Campus reminders need a signed-in workspace',
          message: 'Sign in to manage reminders for your saved courses.',
        ),
      );
    }
    return SliverToBoxAdapter(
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
                  onPressed: () => context.go('/campus'),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Campus dashboard'),
                ),
                TextButton(
                  onPressed: () => context.go('/campus/assignments'),
                  child: const Text('Assignments'),
                ),
                OutlinedButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh'),
                ),
                TextButton(
                  onPressed: () => context.go('/preferences'),
                  child: const Text('Notification preferences'),
                ),
              ],
            ),
            Semantics(
              header: true,
              child: Text(
                'Campus reminders',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            const Text(
              'Saved on this device. Enable Notifications in Preferences, then save a reminder.',
            ),
            const SizedBox(height: 16),
            RepositoryStateView(
              state: ref.watch(campusRemindersProvider),
              loadingLabel: 'Loading Campus reminders',
              errorMessage:
                  'Reminder sources could not be loaded. Please retry.',
              onRetry: _refresh,
              builder: (data) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Times shown in ${data.timeZone}.'),
                  _section(
                    'Assignment deadlines',
                    data.assignments,
                    data,
                    'No upcoming assignment deadlines for active courses.',
                  ),
                  _section(
                    'Exams and course events',
                    data.events,
                    data,
                    'No upcoming course-linked exams or events.',
                  ),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    icon: const Icon(Icons.date_range),
                    label: Text(
                      'Class week: ${_date(data.week.start)} – ${_date(data.week.end.subtract(const Duration(days: 1)))}',
                    ),
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: data.week.date,
                        firstDate: DateTime(1),
                        lastDate: DateTime(9999, 12, 31),
                      );
                      if (date != null && mounted) {
                        ref
                            .read(campusReminderWeekProvider.notifier)
                            .select(date);
                      }
                    },
                  ),
                  const Text(
                    'Each class reminder applies to the selected occurrence only.',
                  ),
                  _section(
                    'Classes',
                    data.classes,
                    data,
                    'No upcoming classes in this week for active courses.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _date(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  Widget _section(
    String title,
    List<CampusReminderItem> items,
    CampusReminders data,
    String empty,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 16),
      Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      if (items.isEmpty) Text(empty),
      for (final item in items)
        Card(
          key: ValueKey('campus-reminder-${item.target.source.key}'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item.target.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(item.courseLabel),
                Text(
                  item.target.date != null
                      ? 'Due ${item.target.date} · All day'
                      : _time(item.target.at!, data.timeZone),
                ),
                ReminderControl(
                  key: ValueKey('${data.ownerId}/${item.target.source.key}'),
                  source: item.target.source,
                  dateOnly: item.target.date != null,
                ),
              ],
            ),
          ),
        ),
    ],
  );
  String _time(DateTime at, String zone) {
    final local = CalendarCalculator.local(at, zone);
    return '${_date(local)} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}
