import 'course_event_dialog.dart';

class ExamDialog extends CourseEventDialog {
  const ExamDialog({
    required super.course,
    required super.zone,
    required super.now,
    super.key,
  }) : super(study: false);
}
