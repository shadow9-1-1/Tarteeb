import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/personal_planner.dart';
import 'time_block_providers.dart';

// Retain the chosen period during navigation; reset at every repository/session change.
final personalPlannerSelectionProvider =
    NotifierProvider<PersonalPlannerSelection, CalendarSelection?>(
      PersonalPlannerSelection.new,
    );

class PersonalPlannerSelection extends Notifier<CalendarSelection?> {
  @override
  CalendarSelection? build() {
    ref.watch(taskRepositoryProvider);
    return null;
  }

  void select(DateTime date, CalendarView view) {
    if (view == CalendarView.month) throw ArgumentError('Choose day or week.');
    state = CalendarSelection(date, view: view);
  }

  void today() => state = null;
}

final personalPlanProvider = FutureProvider.autoDispose<PersonalPlan>((
  ref,
) async {
  final selection = ref.watch(personalPlannerSelectionProvider);
  final settings = ref.watch(accountSettingsStateProvider).asData?.value;
  final persistent = ref.watch(accountSettingsRepositoryProvider) != null;
  final now =
      ref.watch(appNowProvider).asData?.value ?? ref.read(appClockProvider)();
  if (persistent && settings?.ready != true) {
    throw const RepositoryFailure(FailureKind.unknown);
  }
  final zone = settings?.ready == true ? settings!.settings.timeZone : 'UTC';
  final records = await Future.wait<Object>([
    ref.watch(tasksProvider(TaskMode.personal).future),
    ref.watch(personalBlocksProvider.future),
  ]);
  return PersonalPlanner.compute(
    records[0] as List<Task>,
    selection ??
        CalendarSelection(
          CalendarCalculator.local(now, zone),
          view: CalendarView.day,
        ),
    zone,
    blocks: records[1] as List<CalendarDocument>,
  );
}, retry: manualRepositoryRetry);
