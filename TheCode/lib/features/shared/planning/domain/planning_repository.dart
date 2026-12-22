import '../../tasks/domain/task_mode.dart';
import 'planning_document.dart';

/// Issued only after a server transaction acknowledgement. Fetch again for
/// authoritative timestamps; this is not an optimistic document snapshot.
class WriteAcknowledgement {
  const WriteAcknowledgement(this.documentId);
  final String documentId;
}

abstract interface class ProfileRepository {
  String get ownerId;
  DocumentMetadata newMetadata();
  Future<UserDocument?> fetch();
  Future<WriteAcknowledgement> create(UserDocument document);
  Future<WriteAcknowledgement> update(UserDocument document);
}

/// Bound to one authenticated owner. Missing/wrong-mode items are null; failed
/// loads throw. Lists are immutable and exclude archives. No hard deletes.
abstract interface class ModeRepository<T extends PlanningDocument> {
  String get ownerId;
  DocumentMetadata newMetadata();
  Future<T?> fetch(String id, TaskMode mode);
  Future<List<T>> list(TaskMode mode);
  Future<WriteAcknowledgement> create(T document);
  Future<WriteAcknowledgement> update(T document);
}

abstract interface class CourseResourceRepository
    implements ModeRepository<CourseResourceDocument> {
  Future<List<CourseResourceDocument>> forCourse(String courseId);
}

abstract interface class MeetingRepository
    implements ModeRepository<MeetingDocument> {
  Future<List<MeetingDocument>> forCourse(String courseId);
}

abstract interface class CourseFocusRepository
    implements ModeRepository<FocusDocument> {
  Future<List<FocusDocument>> forCourse(String courseId);
  Future<List<FocusDocument>> forAssignments(Set<String> taskIds);
}

abstract interface class CalendarEventRepository
    implements ModeRepository<CalendarDocument> {
  Future<List<CalendarDocument>> exams();
}

class PlanningRepositories {
  const PlanningRepositories({
    required this.profile,
    required this.tasks,
    required this.courses,
    required this.courseResources,
    required this.meetings,
    required this.habits,
    required this.goals,
    required this.projects,
    required this.quickNotes,
    required this.routines,
    required this.focus,
    required this.calendar,
  });
  final ProfileRepository profile;
  final ModeRepository<TaskDocument> tasks;
  final ModeRepository<CourseDocument> courses;
  final CourseResourceRepository courseResources;
  final MeetingRepository meetings;
  final ModeRepository<HabitDocument> habits;
  final ModeRepository<GoalDocument> goals;
  final ModeRepository<ProjectDocument> projects;
  final ModeRepository<QuickNoteDocument> quickNotes;
  final ModeRepository<RoutineDocument> routines;
  final CourseFocusRepository focus;
  final CalendarEventRepository calendar;
}
