import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/calendar/presentation/conflict_list.dart';
import '../application/timetable_providers.dart';
import '../domain/schedule_conflicts.dart';

export '../../shared/calendar/presentation/conflict_list.dart'
    show ConflictList;

/// Read a fresh schedule before saving. Consent is scoped to this draft and
/// account, and a cancelled warning leaves all editor inputs intact.
Future<bool> confirmCampusSchedule(
  BuildContext context,
  WidgetRef ref,
  List<ScheduleConflict> Function(CampusSchedule) check,
) async {
  final repositories = ref.read(planningRepositoriesProvider);
  bool current() =>
      context.mounted &&
      identical(repositories, ref.read(planningRepositoriesProvider));
  final records = await loadCampusSchedule(repositories);
  if (!context.mounted || !current()) return false;
  final conflicts = check(CampusSchedule(records));
  if (conflicts.isEmpty) return true;
  final keep = await showConflictWarning(context, conflicts, records.timeZone);
  return keep && current();
}

Future<bool> confirmCampusTask(
  BuildContext context,
  WidgetRef ref,
  String? id,
  String title,
  DateTime start,
  DateTime end,
) => confirmCampusSchedule(
  context,
  ref,
  (schedule) => schedule.forInterval(
    CalendarEntry(
      id: id ?? '',
      kind: CalendarEntryKind.task,
      title: title,
      at: start,
      until: end,
    ),
  ),
);
