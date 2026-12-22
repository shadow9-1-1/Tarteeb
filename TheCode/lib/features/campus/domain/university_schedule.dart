import '../../shared/planning/domain/planning_document.dart';

const scheduleByteLimit = 512 * 1024;
const universitySchedulePage =
    'https://sisselfservice.zewailcity.edu.eg/PowerCampusSelfService/Registration/Schedule';

enum ScheduleProblem implements Exception {
  size,
  unsupported,
  empty,
  limit,
  picker,
  access,
  conflict,
  save,
}

class UniversitySchedule {
  UniversitySchedule(
    Iterable<CourseDocument> courses,
    Iterable<MeetingDocument> meetings,
  ) : courses = List.unmodifiable(courses),
      meetings = List.unmodifiable(meetings) {
    if (this.meetings.isEmpty || this.courses.isEmpty) {
      throw ScheduleProblem.empty;
    }
    if (this.courses.length > 12 || this.meetings.length > 80) {
      throw ScheduleProblem.limit;
    }
  }
  final List<CourseDocument> courses;
  final List<MeetingDocument> meetings;

  DateTime get firstClass => meetings
      .map((m) => DateTime.parse('${m.validFrom}T00:00:00Z'))
      .reduce((a, b) => a.isBefore(b) ? a : b);
}

abstract interface class ScheduleImportRepository {
  bool get isCurrent;
  Future<UniversitySchedule?> choose(String term);
  Future<int> save(UniversitySchedule schedule);
}
