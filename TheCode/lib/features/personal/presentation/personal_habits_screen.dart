import '../../../core/l10n/app_strings.dart';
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
                    label: Text(context.tr("Personal dashboard")),
                  ),
                ),
                Semantics(
                  header: true,
                  child: Text(
                    context.tr("Personal habits"),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                Text(
                  context.tr(
                    "Build a repeating schedule with the days and reminder time that suit you.",
                  ),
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
                      label: Text(context.tr("Add habit")),
                    ),
                    OutlinedButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: Text(context.tr("Refresh habits")),
                    ),
                    TextButton(
                      onPressed: () => context.go('/personal/calendar'),
                      child: Text(context.tr("Calendar")),
                    ),
                  ],
                ),
                RepositoryStateView(
                  state: state,
                  loadingLabel: context.tr("Loading habits"),
                  errorMessage: context.tr(
                    "Habits could not be loaded. Please retry.",
                  ),
                  retryLabel: context.tr("Retry habits"),
                  onRetry: _refresh,
                  builder: (habits) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (habits.isEmpty)
                        Text(
                          context.tr(
                            "No habits yet. Add a habit to plan your week.",
                          ),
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
                                  '${context.feedback(HabitSchedule.frequency(habit))} · ${HabitSchedule.days(habit).split(', ').map((day) => context.tr(day)).join(context.arabic ? '، ' : ', ')}',
                                ),
                                Text(
                                  context.tr("Starts {0} · {1}", [
                                    context.displayDate(habit.startDate),
                                    habit.timeZone,
                                  ]),
                                ),
                                Text(
                                  habit.reminderMinute == null
                                      ? context.tr("No reminder time")
                                      : context.tr("Reminder time: {0}", [
                                          HabitSchedule.time(
                                            habit.reminderMinute,
                                          ),
                                        ]),
                                ),
                                if (habit.notes.isNotEmpty) Text(habit.notes),
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: OutlinedButton(
                                    onPressed: () => edit(habit),
                                    child: Text(context.tr("Edit habit")),
                                  ),
                                ),
                                HabitProgressControl(habit: habit, now: now),
                                ExpansionTile(
                                  key: PageStorageKey(
                                    'habit-days-${habit.metadata.ownerId}-${habit.metadata.id}',
                                  ),
                                  title: Text(
                                    context.tr("Next scheduled days"),
                                  ),
                                  children: [
                                    Text(
                                      context.tr(
                                        "Device alerts are optional. Save a reminder for a dated occurrence below; device permission and notification preferences apply.",
                                      ),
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
                                              '${context.displayDate(occurrence.date)} · ${context.tr(weekdayLabels[DateTime.parse(occurrence.date).weekday - 1])}',
                                            ),
                                            Text(
                                              occurrence.skipped
                                                  ? context.tr(
                                                      "Habit scheduled · reminder skipped for daylight saving",
                                                    )
                                                  : habit.reminderMinute == null
                                                  ? context.tr("Any time")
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
