import '../../../core/domain/field_validation.dart';
import '../../shared/planning/domain/planning_document.dart';

enum MeetingField { weekday, start, end, from, until, room, title }

extension MeetingLabel on MeetingKind {
  String get label => switch (this) {
    MeetingKind.lecture => 'Lecture',
    MeetingKind.lab => 'Lab',
    MeetingKind.tutorial => 'Tutorial',
  };
}

const meetingDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String meetingTime(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

/// One weekly slot per document. Dates and minutes are local to the saved zone.
class MeetingForm {
  const MeetingForm({
    required this.kind,
    required this.weekday,
    required this.start,
    required this.end,
    required this.from,
    required this.until,
    this.room = '',
    this.title = '',
  });

  final MeetingKind kind;
  final int weekday;
  final String start, end, from, until, room, title;

  static int _minute(String time) {
    final parts = time.trim().split(':');
    return int.parse(parts.first) * 60 + int.parse(parts.last);
  }

  Map<MeetingField, String> get errors {
    final checks = <MeetingField, String?>{
      MeetingField.weekday: weekday < 1 || weekday > 7
          ? 'Choose a day from Monday to Sunday.'
          : null,
      MeetingField.start: validateTime(start.trim(), required: true),
      MeetingField.end: end.trim() == '24:00'
          ? null
          : validateTime(end.trim(), required: true),
      MeetingField.from: validateDate(from.trim(), required: true),
      MeetingField.until: validateDate(until.trim(), required: true),
      MeetingField.room: room.trim().length > 80
          ? 'Use at most 80 characters.'
          : null,
      MeetingField.title: title.trim().length > 160
          ? 'Use at most 160 characters.'
          : null,
    };
    if (checks[MeetingField.start] == null &&
        checks[MeetingField.end] == null &&
        _minute(start) >= _minute(end)) {
      checks[MeetingField.end] = 'End time must be after start time.';
    }
    if (checks[MeetingField.from] == null &&
        checks[MeetingField.until] == null &&
        checks[MeetingField.weekday] == null) {
      // Use UTC only for calendar arithmetic, independent of device DST.
      final first = DateTime.parse('${from.trim()}T00:00:00Z');
      final last = DateTime.parse('${until.trim()}T00:00:00Z');
      if (last.isBefore(first)) {
        checks[MeetingField.until] =
            'End date must be on or after the start date.';
      } else if (last.difference(first).inDays <
          (weekday - first.weekday) % 7) {
        checks[MeetingField.until] =
            'Include at least one ${meetingDays[weekday - 1]} in the date range.';
      }
    }
    return {
      for (final e in checks.entries)
        if (e.value != null) e.key: e.value!,
    };
  }

  MeetingDocument document(
    DocumentMetadata metadata,
    CourseDocument course,
    String zone,
  ) {
    final issues = errors;
    if (issues.isNotEmpty) throw FormatException(issues.values.first);
    if (course.archived || course.metadata.ownerId != metadata.ownerId) {
      throw const FormatException('Choose an active course in this account.');
    }
    return MeetingDocument(
      metadata: metadata,
      courseId: course.metadata.id,
      title: title.trim().isEmpty
          ? '${course.code} · ${kind.label}'
          : title.trim(),
      meetingKind: kind,
      weekday: weekday,
      startMinute: _minute(start),
      endMinute: _minute(end),
      validFrom: from.trim(),
      validUntil: until.trim(),
      timeZone: zone,
      room: room.trim(),
    );
  }
}
