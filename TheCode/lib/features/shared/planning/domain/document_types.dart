part of 'planning_document.dart';

final class UserDocument extends PlanningDocument {
  UserDocument({
    required DocumentMetadata metadata,
    required String displayName,
    required String timeZone,
    TaskMode defaultMode = TaskMode.campus,
    bool? defaultModeSelected,
    ProfileTheme theme = ProfileTheme.system,
    bool notificationsEnabled = false,
    Map<String, double>? gradingScale,
  }) : super(metadata, DocumentKind.user, {
         'displayName': displayName,
         'timeZone': timeZone,
         'defaultMode': defaultMode.name,
         'defaultModeSelected': ?defaultModeSelected,
         'theme': theme.name,
         'notificationsEnabled': notificationsEnabled,
         'gradingScale': ?gradingScale,
       });
  UserDocument._decoded(DocumentMetadata metadata, Map<String, Object?> fields)
    : super(metadata, DocumentKind.user, fields);

  Map<String, double>? get gradingScale =>
      _fields['gradingScale'] as Map<String, double>?;

  String get displayName => _fields['displayName'] as String;
  String get timeZone => _fields['timeZone'] as String;
  TaskMode get defaultMode =>
      TaskMode.values.byName(_fields['defaultMode']! as String);
  bool get defaultModeSelected =>
      _fields['defaultModeSelected'] as bool? ?? false;
  ProfileTheme get theme =>
      ProfileTheme.values.byName(_fields['theme']! as String);
  bool get notificationsEnabled => _fields['notificationsEnabled'] as bool;
}

final class TaskDocument extends PlanningDocument {
  TaskDocument({
    required DocumentMetadata metadata,
    required TaskMode mode,
    bool archived = false,
    required String title,
    String notes = '',
    TaskStatus status = TaskStatus.toDo,
    DateTime? completedAt,
    TaskPriority priority = TaskPriority.normal,
    DateTime? dueAt,
    String? dueDate,
    TaskRepeat? repeat,
    DateTime? startsAt,
    DateTime? endsAt,
    int? estimatedMinutes,
    String? category,
    List<String> tags = const [],
    String? courseId,
    String? projectId,
    TaskChecklist checklist = const TaskChecklist.empty(),
  }) : super(metadata, DocumentKind.task, {
         'mode': mode.name,
         'archived': archived,
         'title': title,
         'notes': notes,
         'status': status.name,
         'completedAt': ?completedAt,
         'priority': priority.name,
         'dueAt': dueAt,
         'dueDate': dueDate,
         if (repeat != null) 'repeat': repeat.toFields(),
         'startsAt': startsAt,
         'endsAt': endsAt,
         'estimatedMinutes': estimatedMinutes,
         'category': category,
         'tags': tags,
         'courseId': courseId,
         'projectId': ?projectId,
         if (checklist.items.isNotEmpty)
           (mode == TaskMode.campus ? 'subtasks' : 'checklist'): checklist
               .toFields(),
       });
  TaskDocument._decoded(DocumentMetadata metadata, Map<String, Object?> fields)
    : super(metadata, DocumentKind.task, fields);

  String get title => _fields['title'] as String;
  String get notes => _fields['notes'] as String;
  TaskStatus get status =>
      TaskStatus.values.byName(_fields['status']! as String);
  DateTime? get completedAt => _fields['completedAt'] as DateTime?;
  TaskPriority get priority =>
      TaskPriority.values.byName(_fields['priority']! as String);
  DateTime? get dueAt => _fields['dueAt'] as DateTime?;
  String? get dueDate => _fields['dueDate'] as String?;
  late final TaskRepeat? repeat = _fields.containsKey('repeat')
      ? TaskRepeat.fromFields(_fields['repeat'])
      : null;

  TaskDocument onDay(String today) {
    if (repeat == null || repeat!.activeDate(today) == dueDate) return this;
    final occurrence = toDomain().onDay(today);
    return TaskDocument._decoded(metadata, {
      ...fields,
      'dueDate': occurrence.dueDate,
      'status': occurrence.status.name,
      'completedAt': null,
      if (fields.containsKey('checklist'))
        'checklist': occurrence.checklist.toFields(),
    });
  }

  DateTime? get startsAt => _fields['startsAt'] as DateTime?;
  DateTime? get endsAt => _fields['endsAt'] as DateTime?;
  int? get estimatedMinutes => _fields['estimatedMinutes'] as int?;
  String? get category => _fields['category'] as String?;
  List<String> get tags => _fields['tags'] as List<String>;
  String? get courseId => _fields['courseId'] as String?;
  String? get projectId => _fields['projectId'] as String?;
  String get stepField => mode == TaskMode.campus ? 'subtasks' : 'checklist';
  TaskChecklist get checklist => _fields.containsKey(stepField)
      ? TaskChecklist.fromFields(_fields[stepField])
      : const TaskChecklist.empty();

  Task toDomain() => Task(
    id: metadata.id,
    revision: metadata.updatedAt,
    repeat: repeat,
    courseId: courseId,
    projectId: projectId,
    title: title,
    mode: mode!,
    notes: notes,
    priority: priority,
    status: status,
    completedAt: completedAt,
    dueDate: dueDate,
    dueAt: dueAt,
    startsAt: startsAt,
    endsAt: endsAt,
    checklist: checklist,
    attributes: TaskAttributes(
      category: category,
      tags: tags,
      estimatedMinutes: estimatedMinutes,
    ),
  );
}

final class CourseDocument extends PlanningDocument {
  CourseDocument({
    required DocumentMetadata metadata,
    bool archived = false,
    required String code,
    required String title,
    required String term,
    String instructor = '',
    String room = '',
    String color = '#6750A4',
    double? credits,
    String? grade,
  }) : super(metadata, DocumentKind.course, {
         'mode': 'campus',
         'archived': archived,
         'code': code,
         'title': title,
         'term': term,
         'instructor': instructor,
         'room': room,
         'color': color,
         'credits': credits,
         'grade': ?grade,
       });
  CourseDocument._decoded(
    DocumentMetadata metadata,
    Map<String, Object?> fields,
  ) : super(metadata, DocumentKind.course, fields);

  String get code => _fields['code'] as String;
  String get title => _fields['title'] as String;
  String get term => _fields['term'] as String;
  String get instructor => _fields['instructor'] as String;
  String get room => _fields['room'] as String;
  String get color => _fields['color'] as String;
  double? get credits => _fields['credits'] as double?;
  String? get grade => _fields['grade'] as String?;
}

final class CourseResourceDocument extends PlanningDocument {
  CourseResourceDocument({
    required DocumentMetadata metadata,
    required String courseId,
    String? url,
    String notes = '',
    bool archived = false,
  }) : super(metadata, DocumentKind.courseResource, {
         'mode': TaskMode.campus.name,
         'archived': archived,
         'courseId': courseId,
         'url': url,
         'notes': notes,
       });

  CourseResourceDocument._decoded(
    DocumentMetadata metadata,
    Map<String, Object?> fields,
  ) : super(metadata, DocumentKind.courseResource, fields);

  String get courseId => _fields['courseId'] as String;
  String? get url => _fields['url'] as String?;
  String get notes => _fields['notes'] as String;
}

final class MeetingDocument extends PlanningDocument {
  MeetingDocument({
    required DocumentMetadata metadata,
    bool archived = false,
    required String courseId,
    required String title,
    required MeetingKind meetingKind,
    required int weekday,
    required int startMinute,
    required int endMinute,
    required String timeZone,
    required String validFrom,
    required String validUntil,
    String room = '',
  }) : super(metadata, DocumentKind.meeting, {
         'mode': 'campus',
         'archived': archived,
         'courseId': courseId,
         'title': title,
         'kind': meetingKind.name,
         'weekday': weekday,
         'startMinute': startMinute,
         'endMinute': endMinute,
         'timeZone': timeZone,
         'validFrom': validFrom,
         'validUntil': validUntil,
         'room': room,
       });
  MeetingDocument._decoded(
    DocumentMetadata metadata,
    Map<String, Object?> fields,
  ) : super(metadata, DocumentKind.meeting, fields);

  String get courseId => _fields['courseId'] as String;
  String get title => _fields['title'] as String;
  MeetingKind get meetingKind =>
      MeetingKind.values.byName(_fields['kind']! as String);
  int get weekday => _fields['weekday'] as int;
  int get startMinute => _fields['startMinute'] as int;
  int get endMinute => _fields['endMinute'] as int;
  String get timeZone => _fields['timeZone'] as String;
  String get validFrom => _fields['validFrom'] as String;
  String get validUntil => _fields['validUntil'] as String;
  String get room => _fields['room'] as String;
}

final class HabitDocument extends PlanningDocument {
  HabitDocument({
    required DocumentMetadata metadata,
    bool archived = false,
    required String title,
    String notes = '',
    required List<int> weekdays,
    int? reminderMinute,
    required String timeZone,
    required String startDate,
  }) : super(metadata, DocumentKind.habit, {
         'mode': 'personal',
         'archived': archived,
         'title': title,
         'notes': notes,
         'weekdays': weekdays,
         'reminderMinute': reminderMinute,
         'timeZone': timeZone,
         'startDate': startDate,
       });
  HabitDocument._decoded(DocumentMetadata metadata, Map<String, Object?> fields)
    : super(metadata, DocumentKind.habit, fields);

  String get title => _fields['title'] as String;
  String get notes => _fields['notes'] as String;
  List<int> get weekdays => _fields['weekdays'] as List<int>;
  late final LocalRepeat schedule = LocalRepeat(startDate, weekdays);
  int? get reminderMinute => _fields['reminderMinute'] as int?;
  String get timeZone => _fields['timeZone'] as String;
  String get startDate => _fields['startDate'] as String;
}

/// Milestone IDs are local to their parent. The entire goal is saved atomically.
final class GoalDocument extends PlanningDocument {
  GoalDocument({
    required DocumentMetadata metadata,
    required String title,
    required String description,
    required String targetDate,
    TaskChecklist milestones = const TaskChecklist.empty(),
    bool archived = false,
  }) : super(metadata, DocumentKind.goal, {
         'mode': 'personal',
         'archived': archived,
         'title': title.trim(),
         'description': description.trim(),
         'targetDate': targetDate,
         'milestones': milestones.toFields(),
       });
  GoalDocument._decoded(DocumentMetadata metadata, Map<String, Object?> fields)
    : super(metadata, DocumentKind.goal, fields);

  String get title => _fields['title'] as String;
  String get description => _fields['description'] as String;
  String get targetDate => _fields['targetDate'] as String;
  late final TaskChecklist milestones = TaskChecklist.fromFields(
    _fields['milestones'],
  );
}

/// Each Personal note stands alone, even when its linked task is archived.
final class QuickNoteDocument extends PlanningDocument {
  static const maxLength = 10000;
  QuickNoteDocument({
    required DocumentMetadata metadata,
    required String body,
    String? taskId,
    bool archived = false,
  }) : super(metadata, DocumentKind.quickNote, {
         'mode': 'personal',
         'archived': archived,
         'body': body.trim(),
         'taskId': taskId,
       });
  QuickNoteDocument._decoded(
    DocumentMetadata metadata,
    Map<String, Object?> fields,
  ) : super(metadata, DocumentKind.quickNote, fields);

  String get body => _fields['body'] as String;
  String? get taskId => _fields['taskId'] as String?;
}

/// Membership lives on Personal tasks so a project never duplicates task data.
final class ProjectDocument extends PlanningDocument {
  ProjectDocument({
    required DocumentMetadata metadata,
    required String title,
    bool archived = false,
    String? group,
    String? description,
    String? startDate,
    String? endDate,
    int? symbol,
  }) : super(metadata, DocumentKind.project, {
         'group': ?group,
         'description': ?description?.trim(),
         'startDate': ?startDate,
         'endDate': ?endDate,
         'symbol': ?symbol,
         'mode': 'personal',
         'archived': archived,
         'title': title.trim(),
       });
  ProjectDocument._decoded(
    DocumentMetadata metadata,
    Map<String, Object?> fields,
  ) : super(metadata, DocumentKind.project, fields);

  String? get group => _fields['group'] as String?;
  String? get description => _fields['description'] as String?;
  String? get startDate => _fields['startDate'] as String?;
  String? get endDate => _fields['endDate'] as String?;
  int? get symbol => _fields['symbol'] as int?;

  String get title => _fields['title'] as String;
}

/// Step order and identity belong to the template. Only the completion flags
/// are scoped to [progressDate] in the account's time zone.
final class RoutineDocument extends PlanningDocument {
  RoutineDocument({
    required DocumentMetadata metadata,
    required String title,
    required RoutineType type,
    required TaskChecklist steps,
    required String progressDate,
    bool archived = false,
  }) : super(metadata, DocumentKind.routine, {
         'mode': 'personal',
         'archived': archived,
         'title': title.trim(),
         'type': type.name,
         'steps': steps.toFields(),
         'progressDate': progressDate,
       });
  RoutineDocument._decoded(
    DocumentMetadata metadata,
    Map<String, Object?> fields,
  ) : super(metadata, DocumentKind.routine, fields);

  String get title => _fields['title'] as String;
  RoutineType get type => RoutineType.values.byName(_fields['type'] as String);
  String get progressDate => _fields['progressDate'] as String;
  late final TaskChecklist steps = TaskChecklist.fromFields(_fields['steps']);
}

final class FocusDocument extends PlanningDocument {
  FocusDocument({
    required DocumentMetadata metadata,
    required TaskMode mode,
    bool archived = false,
    required DateTime startedAt,
    required DateTime endedAt,
    required int durationSeconds,
    String? taskId,
    String? courseId,
    String? studySessionId,
  }) : super(metadata, DocumentKind.focus, {
         'mode': mode.name,
         'archived': archived,
         'startedAt': startedAt,
         'endedAt': endedAt,
         'durationSeconds': durationSeconds,
         'taskId': taskId,
         'courseId': courseId,
         'studySessionId': ?studySessionId,
       });
  FocusDocument._decoded(DocumentMetadata metadata, Map<String, Object?> fields)
    : super(metadata, DocumentKind.focus, fields);

  DateTime get startedAt => _fields['startedAt'] as DateTime;
  DateTime get endedAt => _fields['endedAt'] as DateTime;
  int get durationSeconds => _fields['durationSeconds'] as int;
  String? get taskId => _fields['taskId'] as String?;
  String? get courseId => _fields['courseId'] as String?;
  String? get studySessionId => _fields['studySessionId'] as String?;
}

final class CalendarDocument extends PlanningDocument {
  static const maxLocationLength = 160;

  // Bound before constructing a Duration to avoid integer overflow.
  static bool validDuration(DateTime start, int minutes) {
    final last = DateTime.utc(9999, 12, 31, 23, 59, 59, 999, 999);
    return minutes > 0 && minutes <= last.difference(start.toUtc()).inMinutes;
  }

  factory CalendarDocument.exam({
    required DocumentMetadata metadata,
    required CourseDocument course,
    required DateTime startsAt,
    required String timeZone,
    required int durationMinutes,
    required String location,
  }) => CalendarDocument._courseEvent(
    metadata: metadata,
    course: course,
    startsAt: startsAt,
    timeZone: timeZone,
    durationMinutes: durationMinutes,
    location: location,
    study: false,
  );

  factory CalendarDocument.studySession({
    required DocumentMetadata metadata,
    required CourseDocument course,
    required DateTime startsAt,
    required String timeZone,
    required int durationMinutes,
  }) => CalendarDocument._courseEvent(
    metadata: metadata,
    course: course,
    startsAt: startsAt,
    timeZone: timeZone,
    durationMinutes: durationMinutes,
    study: true,
  );

  factory CalendarDocument._courseEvent({
    required bool study,
    required DocumentMetadata metadata,
    required CourseDocument course,
    required DateTime startsAt,
    required String timeZone,
    required int durationMinutes,
    String? location,
  }) {
    if (course.archived || course.metadata.ownerId != metadata.ownerId) {
      throw const FormatException('Choose an active course in this account.');
    }
    if (!validDuration(startsAt, durationMinutes)) {
      throw const FormatException('Invalid event duration.');
    }
    return CalendarDocument._decoded(metadata, {
      'mode': TaskMode.campus.name,
      'archived': false,
      'title': '${course.code} · ${study ? 'Study session' : 'Exam'}',
      'notes': '',
      'startsAt': startsAt.toUtc(),
      'endsAt': startsAt.toUtc().add(Duration(minutes: durationMinutes)),
      'timeZone': timeZone,
      'sourceType': CalendarSource.course.name,
      'sourceId': course.metadata.id,
      'eventType': study ? 'studySession' : 'exam',
      'durationMinutes': durationMinutes,
      if (location != null) 'location': location.trim(),
    });
  }

  CalendarDocument({
    required DocumentMetadata metadata,
    required TaskMode mode,
    bool archived = false,
    required String title,
    String notes = '',
    required DateTime startsAt,
    required DateTime endsAt,
    required String timeZone,
    CalendarSource? sourceType,
    String? sourceId,
  }) : super(metadata, DocumentKind.calendar, {
         'mode': mode.name,
         'archived': archived,
         'title': title,
         'notes': notes,
         'startsAt': startsAt,
         'endsAt': endsAt,
         'timeZone': timeZone,
         'sourceType': sourceType?.name,
         'sourceId': sourceId,
       });
  CalendarDocument._decoded(
    DocumentMetadata metadata,
    Map<String, Object?> fields,
  ) : super(metadata, DocumentKind.calendar, fields);

  String get title => _fields['title'] as String;
  String get notes => _fields['notes'] as String;
  DateTime get startsAt => _fields['startsAt'] as DateTime;
  DateTime get endsAt => _fields['endsAt'] as DateTime;
  String get timeZone => _fields['timeZone'] as String;
  CalendarSource? get sourceType => _fields['sourceType'] == null
      ? null
      : CalendarSource.values.byName(_fields['sourceType']! as String);
  String? get sourceId => _fields['sourceId'] as String?;
  bool get isExam => _fields['eventType'] == 'exam';
  bool get isStudySession => _fields['eventType'] == 'studySession';
  int? get durationMinutes => _fields['durationMinutes'] as int?;
  String? get location => _fields['location'] as String?;
}
