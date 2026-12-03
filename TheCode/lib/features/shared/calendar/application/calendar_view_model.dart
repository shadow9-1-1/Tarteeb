import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/repository_failure.dart';
import '../../../../core/state/app_clock.dart';
import '../../../../core/state/repository_async.dart';
import '../../planning/application/planning_revision.dart';
import '../../planning/domain/planning_records.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/calendar.dart';
import '../domain/calendar_repository.dart';

final calendarRepositoryProvider = Provider<CalendarRepository>(
  (ref) =>
      throw StateError('Configure CalendarRepository at the composition root.'),
);
final calendarRecordsProvider = FutureProvider.autoDispose
    .family<PlanningRecords, TaskMode>((ref, mode) {
      ref.watch(planningRevisionProvider(mode));
      return loadRepository(() async {
        final repository = ref.watch(calendarRepositoryProvider);
        final records = await repository.read(mode);
        if (records.ownerId != repository.ownerId) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        return records;
      });
    }, retry: manualRepositoryRetry);

final calendarSelectionProvider = NotifierProvider.autoDispose
    .family<CalendarViewModel, CalendarSelection?, TaskMode>(
      CalendarViewModel.new,
    );

class CalendarViewModel extends Notifier<CalendarSelection?> {
  CalendarViewModel(this.mode);
  final TaskMode mode;
  @override
  CalendarSelection? build() {
    ref.watch(calendarRepositoryProvider); // reset navigation on owner change
    return null;
  }

  void select(DateTime date, CalendarView view) =>
      state = CalendarSelection(date, view: view);
  void move(CalendarSelection selection, int direction) {
    final next = selection.move(direction);
    if (next != null) state = next;
  }

  void today(String zone, CalendarView view) => select(
    CalendarCalculator.local(ref.read(appClockProvider)(), zone),
    view,
  );
}

final calendarPageProvider = FutureProvider.autoDispose
    .family<CalendarPage, TaskMode>((ref, mode) async {
      final records = ref.watch(calendarRecordsProvider(mode).future);
      final selection = ref.watch(calendarSelectionProvider(mode));
      final settings = ref.watch(accountSettingsStateProvider).asData?.value;
      final now = selection == null
          ? ref.watch(appNowProvider).asData?.value ??
                ref.read(appClockProvider)()
          : null;
      final snapshot = await records;
      final zone = settings?.ready == true
          ? settings!.settings.timeZone
          : snapshot.timeZone;
      return CalendarCalculator.compute(
        snapshot,
        mode,
        selection ?? CalendarSelection(CalendarCalculator.local(now!, zone)),
        timeZone: zone,
      );
    }, retry: manualRepositoryRetry);
