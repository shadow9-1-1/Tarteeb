import '../features/personal/data/firebase_habit_completion_repository.dart';
import '../features/personal/domain/habit_completion.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/personal/application/habit_providers.dart';
import '../features/campus/application/campus_providers.dart';
import '../features/campus/data/firebase_course_file_repository.dart';
import '../features/campus/domain/course_file.dart';
import '../features/campus/domain/university_schedule.dart';
import '../features/campus/data/firebase_schedule_import_repository.dart';
import '../features/shared/planning/domain/planning_records.dart';
import '../features/personal/application/time_block_providers.dart';
import '../features/personal/data/in_memory_personal_repository.dart';
import '../features/shared/calendar/data/planning_calendar_repository.dart';
import '../features/shared/calendar/data/task_calendar_repository.dart';
import '../features/shared/calendar/domain/calendar_repository.dart';
import '../features/shared/tasks/application/task_providers.dart';

import '../core/domain/repository_failure.dart';
import '../core/firebase/firebase_clients.dart';
import '../features/shared/planning/data/firestore_planning_repository.dart';
import '../features/shared/planning/data/owner_document_store.dart';
import '../features/shared/planning/domain/planning_repository.dart';
import '../features/shared/registration/application/registration_view_model.dart';
import '../features/shared/dashboard/data/planning_dashboard_repository.dart';
import '../features/shared/dashboard/data/cached_dashboard_repository.dart';
import '../features/shared/planning/application/planning_revision.dart';
import '../features/shared/dashboard/domain/dashboard_repository.dart';
import '../features/shared/planning/application/planning_providers.dart';
import '../features/shared/planning/application/planning_session.dart';
import '../features/shared/tasks/data/firebase_task_repository.dart';
import '../features/shared/tasks/domain/task_repository.dart';
import '../features/shared/search/domain/content_search_repository.dart';
import '../features/shared/search/data/task_content_search_repository.dart';
import '../features/shared/focus/application/focus_session_records.dart';
import '../features/shared/summary/domain/productivity_summary.dart';
import '../features/shared/summary/data/planning_summary_repository.dart';
import '../features/shared/summary/data/preview_summary_repository.dart';
import '../features/shared/data_export/data/firebase_data_export_repository.dart';
import '../features/shared/data_export/domain/data_export_repository.dart';
import '../features/shared/reminders/application/reminder_controller.dart';

ScheduleImportRepository composeScheduleImportRepository(Ref ref) {
  final session = ref.watch(planningSessionProvider);
  final clients = ref.watch(firebaseClientsProvider);
  final accounts = ref.watch(registrationRepositoryProvider)!;
  return FirebaseScheduleImportRepository(
    OwnerDocumentStore(
      auth: clients.auth,
      firestore: clients.firestore,
      sessionIsCurrent: () =>
          session.active && session.ownerId == accounts.readyOwnerId,
    ),
  );
}

CourseFileRepository composeCourseFileRepository(Ref ref) {
  final session = ref.watch(planningSessionProvider);
  final accounts = ref.watch(registrationRepositoryProvider)!;
  return FirebaseCourseFileRepository(
    ref.watch(firebaseClientsProvider),
    () => session.active && accounts.readyOwnerId == session.ownerId,
  );
}

DataExportRepository? composeDataExportRepository(Ref ref) {
  final clients = ref.watch(firebaseClientsProvider);
  final accounts = ref.watch(registrationRepositoryProvider)!;
  if (accounts.readyOwnerId == null) return null;
  final session = ref.watch(planningSessionProvider);
  return FirebaseDataExportRepository(
    auth: clients.auth,
    firestore: clients.firestore,
    ownerId: session.ownerId,
    sessionIsCurrent: () =>
        session.active && accounts.readyOwnerId == session.ownerId,
    reminders: ref.watch(reminderControllerProvider)!.repository,
  );
}

ProductivitySummaryRepository composeSummaryRepository(Ref ref) =>
    ref.watch(persistentTasksEnabledProvider)
    ? PlanningSummaryRepository(ref.watch(planningRepositoriesProvider))
    : PreviewSummaryRepository(
        ref.watch(taskRepositoryProvider),
        ref.watch(focusSessionRepositoryProvider),
        habits: ref.watch(personalHabitRepositoryProvider),
      );

ContentSearchRepository composeContentSearchRepository(Ref ref) =>
    ref.watch(persistentTasksEnabledProvider)
    ? PlanningDashboardRepository(ref.watch(planningRepositoriesProvider))
    : TaskContentSearchRepository(ref.watch(taskRepositoryProvider));

DashboardRepository composeDashboardRepository(Ref ref) {
  final session = ref.watch(planningSessionProvider);
  final repository = CachedDashboardRepository(
    PlanningDashboardRepository(ref.watch(planningRepositoriesProvider)),
    revision: (mode) => ref.read(planningRevisionProvider(mode)),
    isCurrent: () => session.active,
  );
  ref.onDispose(repository.dispose);
  return repository;
}

InMemoryTimeBlockRepository composeDemoBlocks(Ref ref) {
  ref.watch(taskRepositoryProvider);
  return InMemoryTimeBlockRepository('demo');
}

CalendarRepository composeCalendarRepository(Ref ref) {
  if (ref.watch(persistentTasksEnabledProvider)) {
    return PlanningCalendarRepository(ref.watch(planningRepositoriesProvider));
  }
  final source = ref.watch(campusSourceProvider);
  return TaskCalendarRepository(
    ref.watch(taskRepositoryProvider),
    habits: ref.watch(personalHabitRepositoryProvider),
    calendar: ref.watch(timeBlockRepositoryProvider),
    campusSchedule: () async {
      final data = await source();
      final timetable = data.sampleTimetable();
      return PlanningRecords(
        ownerId: timetable.ownerId,
        timeZone: timetable.timeZone,
        courses: timetable.courses,
        meetings: timetable.meetings,
        calendar: data.sampleExams().calendar,
      );
    },
  );
}

TaskRepository composePersistentTaskRepository(Ref ref) {
  ref.watch(
    planningRepositoriesProvider,
  ); // invalidates on every session boundary
  final clients = ref.watch(firebaseClientsProvider);
  final session = ref.watch(planningSessionProvider);
  return FirebaseTaskRepository(
    auth: clients.auth,
    firestore: clients.firestore,
    accounts: ref.watch(registrationRepositoryProvider)!,
    sessionIsCurrent: () => session.active,
  );
}

PlanningRepositories composePlanningRepositories(Ref ref) {
  final clients = ref.watch(firebaseClientsProvider);
  final session = ref.watch(planningSessionProvider);
  final accounts = ref.watch(registrationRepositoryProvider)!;
  final owner = session.ownerId;
  if (owner != clients.auth.currentUser?.uid ||
      owner != accounts.readyOwnerId) {
    throw const RepositoryFailure(FailureKind.unauthenticated);
  }
  return firestorePlanningRepositories(
    OwnerDocumentStore(
      auth: clients.auth,
      firestore: clients.firestore,
      sessionIsCurrent: () => session.active && accounts.readyOwnerId == owner,
    ),
  );
}

HabitCompletionRepository composeHabitCompletionRepository(Ref ref) {
  final clients = ref.watch(firebaseClientsProvider);
  final session = ref.watch(planningSessionProvider);
  final accounts = ref.watch(registrationRepositoryProvider)!;
  return FirebaseHabitCompletionRepository(
    auth: clients.auth,
    firestore: clients.firestore,
    ownerId: session.ownerId,
    sessionIsCurrent: () =>
        session.active && accounts.readyOwnerId == session.ownerId,
  );
}
