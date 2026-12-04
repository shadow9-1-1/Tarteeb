import '../application/habit_completion_providers.dart';
import 'habit_progress_control.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/state/app_clock.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/reminders/domain/reminder.dart';
import '../../shared/reminders/presentation/reminder_control.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/habit_providers.dart';
import '../domain/habit_schedule.dart';
import 'habit_editor_dialog.dart';

class PersonalHabitsScreen extends ConsumerStatefulWidget {
  const PersonalHabitsScreen({super.key});
  @override
  ConsumerState<PersonalHabitsScreen> createState() => _HabitsState();
}

class _HabitsState extends ConsumerState<PersonalHabitsScreen>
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
    ref.invalidate(personalHabitsProvider);
    ref.invalidate(habitCompletionsProvider);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(personalHabitsProvider);
    final now =
        ref.watch(appNowProvider).asData?.value ?? ref.read(appClockProvider)();
    final settings = ref.watch(accountSettingsStateProvider).asData?.value;
    final zone = settings?.ready == true ? settings!.settings.timeZone : 'UTC';
    final ready =
        ref.watch(accountSettingsRepositoryProvider) == null ||
        settings?.ready == true;
    Future<void> edit(HabitDocument? habit) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => HabitEditorDialog(habit: habit, zone: zone, now: now),
    );
    return SliverToBoxAdapter(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => context.go('/personal'),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Personal dashboard'),
                  ),
                ),
                Semantics(
                  header: true,
                  child: Text(
                    'Personal habits',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const Text(
                  'Build a repeating schedule with the days and reminder time that suit you.',
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: state.hasValue && ready
                          ? () => edit(null)
                          : null,
                      icon: const Icon(Icons.add),
                      label: const Text('Add habit'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Refresh habits'),
                    ),
                    TextButton(
                      onPressed: () => context.go('/personal/calendar'),
                      child: const Text('Calendar'),
                    ),
                  ],
                ),
                RepositoryStateView(
                  state: state,
                  loadingLabel: 'Loading habits',
                  errorMessage: 'Habits could not be loaded. Please retry.',
                  retryLabel: 'Retry habits',
                  onRetry: _refresh,
                  builder: (habits) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (habits.isEmpty)
                        const Text(
                          'No habits yet. Add a habit to plan your week.',
                        ),
                      for (final habit in habits)
                        Card(
                          key: ValueKey('habit-${habit.metadata.id}'),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  habit.title,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                Text(
                                  '${HabitSchedule.frequency(habit)} · ${HabitSchedule.days(habit)}',
                                ),
                                Text(
                                  'Starts ${habit.startDate} · ${habit.timeZone}',
                                ),
                                Text(
                                  habit.reminderMinute == null
                                      ? 'No reminder time'
                                      : 'Reminder time: ${HabitSchedule.time(habit.reminderMinute)}',
                                ),
                                if (habit.notes.isNotEmpty) Text(habit.notes),
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: OutlinedButton(
                                    onPressed: () => edit(habit),
                                    child: const Text('Edit habit'),
                                  ),
                                ),
                                HabitProgressControl(habit: habit, now: now),
                                ExpansionTile(
                                  key: PageStorageKey(
                                    'habit-days-${habit.metadata.ownerId}-${habit.metadata.id}',
                                  ),
                                  title: const Text('Next scheduled days'),
                                  children: [
                                    const Text(
                                      'Device alerts are optional. Save a reminder for a dated occurrence below; device permission and notification preferences apply.',
                                    ),
                                    for (final occurrence in HabitSchedule.next(
                                      habit,
                                      now,
                                    ))
                                      Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Text(
                                              '${occurrence.date} · ${weekdayLabels[DateTime.parse(occurrence.date).weekday - 1]}',
                                            ),
                                            Text(
                                              occurrence.skipped
                                                  ? 'Habit scheduled · reminder skipped for daylight saving'
                                                  : habit.reminderMinute == null
                                                  ? 'Any time'
                                                  : '${HabitSchedule.time(habit.reminderMinute)} ${habit.timeZone}',
                                            ),
                                            if (occurrence.reminderAt?.isAfter(
                                                  now,
                                                ) ==
                                                true)
                                              ReminderControl(
                                                initialLeadMinutes: 0,
                                                key: ValueKey(
                                                  '${habit.metadata.id}/${occurrence.date}/${habit.reminderMinute}',
                                                ),
                                                source: ReminderSource(
                                                  mode: TaskMode.personal,
                                                  kind: CalendarEntryKind.habit,
                                                  id: habit.metadata.id,
                                                  occurrenceDate:
                                                      occurrence.date,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
