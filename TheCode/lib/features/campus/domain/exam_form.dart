import 'course_event_form.dart';

typedef ExamField = CourseEventField;

class ExamForm extends CourseEventForm {
  const ExamForm({
    required super.date,
    required super.time,
    required super.duration,
    required super.location,
    required super.zone,
  });
}
