import 'planning_document.dart';
import '../../settings/domain/profile_preferences.dart';

class PlanningRecords {
  PlanningRecords({
    required this.ownerId,
    required this.timeZone,
    List<TaskDocument> tasks = const [],
    List<CourseDocument> courses = const [],
    List<MeetingDocument> meetings = const [],
    List<HabitDocument> habits = const [],
    List<FocusDocument> focus = const [],
    List<CalendarDocument> calendar = const [],
  }) : tasks = List.unmodifiable(tasks),
       courses = List.unmodifiable(courses),
       meetings = List.unmodifiable(meetings),
       habits = List.unmodifiable(habits),
       focus = List.unmodifiable(focus),
       calendar = List.unmodifiable(calendar) {
    final keys = <String>{};
    for (final record in <PlanningDocument>[
      ...tasks,
      ...courses,
      ...meetings,
      ...habits,
      ...focus,
      ...calendar,
    ]) {
      if (record.metadata.ownerId != ownerId ||
          !keys.add('${record.kind.name}/${record.metadata.id}')) {
        throw const FormatException(
          'Invalid planning ownership or duplicate record.',
        );
      }
    }
    if (!ProfilePreferences.validTimeZone(timeZone)) {
      throw const FormatException('Invalid planning time zone.');
    }
  }
  final String ownerId, timeZone;
  final List<TaskDocument> tasks;
  final List<CourseDocument> courses;
  final List<MeetingDocument> meetings;
  final List<HabitDocument> habits;
  final List<FocusDocument> focus;
  final List<CalendarDocument> calendar;
}
