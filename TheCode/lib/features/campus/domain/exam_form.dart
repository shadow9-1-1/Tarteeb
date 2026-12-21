import 'package:timezone/timezone.dart' as tz;

import '../../../core/domain/field_validation.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/settings/domain/profile_preferences.dart';

enum ExamField { date, time, duration, location }

/// Interpret the entered wall time in the course screen's account zone.
/// Duration is elapsed time, including when clocks change during the exam.
class ExamForm {
  const ExamForm({
    required this.date,
    required this.time,
    required this.duration,
    required this.location,
    required this.zone,
  });
  final String date, time, duration, location, zone;

  int? get _minutes => RegExp(r'^[0-9]+$').hasMatch(duration.trim())
      ? int.tryParse(duration.trim())
      : null;

  DateTime? _start() {
    if (!ProfilePreferences.validTimeZone(zone)) return null;
    final wall = DateTime.parse('${date.trim()}T${time.trim()}:00Z');
    final local = tz.TZDateTime(
      tz.getLocation(zone),
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
    );
    if (local.year != wall.year ||
        local.month != wall.month ||
        local.day != wall.day ||
        local.hour != wall.hour ||
        local.minute != wall.minute) {
      return null;
    }
    // Use the same concrete UTC type as Firestore for write reconciliation.
    return DateTime.fromMicrosecondsSinceEpoch(
      local.microsecondsSinceEpoch,
      isUtc: true,
    );
  }

  Map<ExamField, String> get errors {
    final errors = <ExamField, String>{};
    final dateError = validateDate(date.trim(), required: true);
    final timeError = validateTime(time.trim(), required: true);
    if (dateError != null) errors[ExamField.date] = dateError;
    if (timeError != null) errors[ExamField.time] = timeError;
    final minutes = _minutes;
    if (errors.isEmpty) {
      final start = _start();
      if (start == null) {
        errors[ExamField.time] = 'Choose a valid local time in $zone.';
      } else if (start.year < 1 || start.year > 9999) {
        errors[ExamField.date] = 'Choose a date within the supported range.';
      } else if (minutes != null &&
          minutes > 0 &&
          !CalendarDocument.validExamDuration(start, minutes)) {
        errors[ExamField.duration] = 'The exam must end before year 10000.';
      }
    }
    if (minutes == null || minutes < 1) {
      errors[ExamField.duration] = 'Enter a positive whole number of minutes.';
    }
    if (location.trim().isEmpty) {
      errors[ExamField.location] = 'Enter the exam location.';
    } else if (location.trim().length > CalendarDocument.maxLocationLength) {
      errors[ExamField.location] =
          'Use at most ${CalendarDocument.maxLocationLength} characters.';
    }
    return errors;
  }

  CalendarDocument document(DocumentMetadata metadata, CourseDocument? course) {
    if (course == null) throw const FormatException('Choose a course.');
    final issues = errors;
    if (issues.isNotEmpty) throw FormatException(issues.values.first);
    return CalendarDocument.exam(
      metadata: metadata,
      course: course,
      startsAt: _start()!,
      timeZone: zone,
      durationMinutes: _minutes!,
      location: location,
    );
  }
}
