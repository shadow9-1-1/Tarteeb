import 'package:timezone/timezone.dart' as tz;

import '../../../core/domain/field_validation.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/settings/domain/profile_preferences.dart';

enum CourseEventField { date, time, duration, location }

/// Interpret the entered wall time in the course screen's account zone.
/// Duration is elapsed time, including when clocks change during the event.
class CourseEventForm {
  const CourseEventForm({
    required this.date,
    required this.time,
    required this.duration,
    this.location = '',
    this.study = false,
    required this.zone,
  });
  final bool study;
  final String date, time, duration, location, zone;

  int? get _minutes => RegExp(r'^[0-9]+$').hasMatch(duration.trim())
      ? int.tryParse(duration.trim())
      : null;

  ({DateTime start, DateTime end})? get preview {
    if (errors.isNotEmpty) return null;
    final start = _start()!;
    return (start: start, end: start.add(Duration(minutes: _minutes!)));
  }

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

  Map<CourseEventField, String> get errors {
    final errors = <CourseEventField, String>{};
    final dateError = validateDate(date.trim(), required: true);
    final timeError = validateTime(time.trim(), required: true);
    if (dateError != null) errors[CourseEventField.date] = dateError;
    if (timeError != null) errors[CourseEventField.time] = timeError;
    final minutes = _minutes;
    if (errors.isEmpty) {
      final start = _start();
      if (start == null) {
        errors[CourseEventField.time] = 'Choose a valid local time in $zone.';
      } else if (start.year < 1 || start.year > 9999) {
        errors[CourseEventField.date] =
            'Choose a date within the supported range.';
      } else if (minutes != null &&
          minutes > 0 &&
          !CalendarDocument.validDuration(start, minutes)) {
        errors[CourseEventField.duration] =
            'The event must end before year 10000.';
      }
    }
    if (!study && (minutes == null || minutes < 1)) {
      errors[CourseEventField.duration] =
          'Enter a positive whole number of minutes.';
    }
    if (study) {
      if (minutes == null || minutes < 1 || minutes > 180) {
        errors[CourseEventField.duration] = 'Enter 1 to 180 whole minutes.';
      }
    } else if (location.trim().isEmpty) {
      errors[CourseEventField.location] = 'Enter the exam location.';
    } else if (location.trim().length > CalendarDocument.maxLocationLength) {
      errors[CourseEventField.location] =
          'Use at most ${CalendarDocument.maxLocationLength} characters.';
    }
    return errors;
  }

  CalendarDocument document(DocumentMetadata metadata, CourseDocument? course) {
    if (course == null) throw const FormatException('Choose a course.');
    final issues = errors;
    if (issues.isNotEmpty) throw FormatException(issues.values.first);
    if (study) {
      return CalendarDocument.studySession(
        metadata: metadata,
        course: course,
        startsAt: _start()!,
        timeZone: zone,
        durationMinutes: _minutes!,
      );
    }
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
