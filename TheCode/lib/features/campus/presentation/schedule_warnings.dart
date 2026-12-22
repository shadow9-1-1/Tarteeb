import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/calendar/application/calendar_view_model.dart';
import '../../shared/calendar/application/schedule_review.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/calendar/presentation/conflict_list.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/campus_providers.dart';
import '../application/timetable_providers.dart';
import '../domain/schedule_conflicts.dart';

export '../../shared/calendar/presentation/conflict_list.dart'
    show ConflictList;

/// Read a fresh schedule before saving. Consent is scoped to this draft and
/// account, and a cancelled warning leaves all editor inputs intact.
Future<bool> confirmCampusSchedule(
  BuildContext context,
  WidgetRef ref,
  List<ScheduleConflict> Function(CampusSchedule) check, {
  bool Function(PlanningRecords)? eligible,
}) {
  final repositories = ref.read(planningRepositoriesProvider);
  return reviewSchedule(
    context,
    isCurrent: () =>
        identical(repositories, ref.read(planningRepositoriesProvider)),
    read: () async {
      final records = await loadCampusSchedule(repositories);
      if (!context.mounted || (eligible != null && !eligible(records))) {
        return null;
      }
      return ScheduleReview(records.timeZone, check(CampusSchedule(records)));
    },
  );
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

/// Offline demo tasks share their session calendar with the sample Campus
/// timetable and exams. Never fall back to samples on an authenticated read.
Future<bool> confirmDemoCampusTask(
  BuildContext context,
  WidgetRef ref,
  String? id,
  String title,
  DateTime start,
  DateTime end,
) {
  final calendar = ref.read(calendarRepositoryProvider);
  final source = ref.read(campusSourceProvider);
  final draft = CalendarEntry(
    id: id ?? '',
    kind: CalendarEntryKind.task,
    title: title,
    at: start,
    until: end,
  );
  return reviewSchedule(
    context,
    isCurrent: () =>
        identical(calendar, ref.read(calendarRepositoryProvider)) &&
        identical(source, ref.read(campusSourceProvider)),
    read: () async {
      final saved = await calendar.read(TaskMode.campus);
      final campus = await source();
      final timetable = campus.sampleTimetable();
      final records = PlanningRecords(
        ownerId: calendar.ownerId,
        timeZone: saved.timeZone,
        tasks: saved.tasks,
        courses: timetable.courses,
        meetings: timetable.meetings,
        calendar: [...saved.calendar, ...campus.sampleExams().calendar],
      );
      return ScheduleReview(
        records.timeZone,
        CampusSchedule(records).forInterval(draft),
      );
    },
  );
}
