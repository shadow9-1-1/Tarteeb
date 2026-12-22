import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/domain/field_validation.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/settings/domain/profile_preferences.dart';
import '../domain/university_schedule.dart';

/// Supports the weekly VEVENTs emitted by Zewail City's SS-to-ical exporter.
/// The exporter generates a fresh UID on every run, so identity uses the
/// normalized term, course code and weekly slot instead.
class SsToIcal {
  static const zone = 'Africa/Cairo';
  static String _id(List<Object> parts) =>
      'ss_${sha256.convert(utf8.encode(jsonEncode(parts)))}';

  static UniversitySchedule decode(Uint8List bytes, String owner, String term) {
    if (bytes.isEmpty) throw ScheduleProblem.empty;
    if (bytes.length > scheduleByteLimit) throw ScheduleProblem.size;
    term = term.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (term.isEmpty || term.length > 80) throw ScheduleProblem.unsupported;
    try {
      final raw = utf8.decode(bytes).replaceAll(RegExp(r'\r?\n[ \t]'), '');
      final lines = const LineSplitter().convert(raw.trim());
      if (lines.length < 2 ||
          lines.first != 'BEGIN:VCALENDAR' ||
          lines.last != 'END:VCALENDAR') {
        throw ScheduleProblem.unsupported;
      }
      final courses = <String, CourseDocument>{};
      final meetings = <String, MeetingDocument>{};
      final header = <String, String>{};
      Map<String, String>? event;
      for (final line in lines.skip(1).take(lines.length - 2)) {
        if (line == 'BEGIN:VEVENT' && event == null) {
          event = {};
        } else if (line == 'END:VEVENT' && event != null) {
          _slot(event, owner, term, courses, meetings);
          event = null;
        } else {
          final index = line.indexOf(':');
          if (index < 1) throw ScheduleProblem.unsupported;
          final key = line.substring(0, index);
          final allowed = event == null
              ? const {
                  'PRODID',
                  'VERSION',
                  'CALSCALE',
                  'METHOD',
                  'X-PUBLISHED-TTL',
                }
              : const {
                  'UID',
                  'SUMMARY',
                  'DTSTAMP',
                  'DTSTART',
                  'DTEND',
                  'LOCATION',
                  'RRULE',
                };
          final target = event ?? header;
          if (!allowed.contains(key) || target.containsKey(key)) {
            throw ScheduleProblem.unsupported;
          }
          target[key] = line.substring(index + 1);
        }
      }
      if (event != null ||
          header['PRODID'] != 'adamgibbons/ics' ||
          header['VERSION'] != '2.0' ||
          header['METHOD'] != 'PUBLISH') {
        throw ScheduleProblem.unsupported;
      }
      return UniversitySchedule(courses.values, meetings.values);
    } on FormatException {
      throw ScheduleProblem.unsupported;
    }
  }

  static String _text(String value) => value
      .replaceAllMapped(
        RegExp(r'\\([,;\\nN])'),
        (m) => m[1]!.toLowerCase() == 'n' ? ' ' : m[1]!,
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static DateTime _time(String? value, {bool utc = false}) {
    if (value == null ||
        !RegExp(r'^\d{8}T\d{6}Z?$').hasMatch(value) ||
        value.endsWith('Z') != utc) {
      throw ScheduleProblem.unsupported;
    }
    final date =
        '${value.substring(0, 4)}-${value.substring(4, 6)}-${value.substring(6, 8)}';
    final time = '${value.substring(9, 11)}:${value.substring(11, 13)}';
    if (validateDate(date) != null ||
        validateTime(time) != null ||
        value.substring(13, 15) != '00') {
      throw ScheduleProblem.unsupported;
    }
    // Treat floating values as wall-clock components, independent of the phone.
    final parsed = DateTime.parse('${date}T$time:00Z');
    if (!utc) return parsed;
    if (!ProfilePreferences.validTimeZone(zone)) {
      throw ScheduleProblem.unsupported;
    }
    return tz.TZDateTime.from(parsed, tz.getLocation(zone));
  }

  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  static void _slot(
    Map<String, String> fields,
    String owner,
    String term,
    Map<String, CourseDocument> courses,
    Map<String, MeetingDocument> meetings,
  ) {
    if ((fields['SUMMARY']?.length ?? 0) > 512) {
      throw ScheduleProblem.unsupported;
    }
    final summary = RegExp(r'^(.+?) - (.+) \(([^()]+)\)$')
        .firstMatch(_text(fields['SUMMARY'] ?? ''));
    final rule = RegExp(r'^FREQ=WEEKLY;UNTIL=(\d{8}T\d{6}Z)$')
        .firstMatch(fields['RRULE'] ?? '');
    if (summary == null || rule == null) throw ScheduleProblem.unsupported;
    final code = summary[1]!.trim();
    final title = summary[2]!.trim();
    final kind = switch (summary[3]!.toLowerCase().trim()) {
      'lecture' || 'lec' => MeetingKind.lecture,
      'lab' || 'laboratory' => MeetingKind.lab,
      'tutorial' || 'tut' || 'section' => MeetingKind.tutorial,
      _ => throw ScheduleProblem.unsupported,
    };
    final start = _time(fields['DTSTART']);
    final end = _time(fields['DTEND']);
    final until = _time(rule[1], utc: true);
    if (_day(start) != _day(end) ||
        !start.isBefore(end) ||
        _day(start).compareTo(_day(until)) > 0) {
      throw ScheduleProblem.unsupported;
    }
    final courseId = _id([term.toLowerCase(), code.toUpperCase()]);
    final course = courses.putIfAbsent(
      courseId,
      () => CourseDocument(
        metadata: DocumentMetadata(id: courseId, ownerId: owner),
        code: code,
        title: title,
        term: term,
      ),
    );
    if (course.title != title) throw ScheduleProblem.unsupported;
    final minute = start.hour * 60 + start.minute;
    final id = _id([courseId, kind.name, start.weekday, minute]);
    final meeting = MeetingDocument(
      metadata: DocumentMetadata(id: id, ownerId: owner),
      courseId: courseId,
      title: title,
      meetingKind: kind,
      weekday: start.weekday,
      startMinute: minute,
      endMinute: end.hour * 60 + end.minute,
      timeZone: zone,
      validFrom: _day(start),
      validUntil: _day(until),
      room: _text(fields['LOCATION'] ?? ''),
    );
    final old = meetings[id];
    if (old != null &&
        (old.endMinute != meeting.endMinute ||
            old.room != meeting.room ||
            old.validFrom != meeting.validFrom ||
            old.validUntil != meeting.validUntil)) {
      throw ScheduleProblem.unsupported;
    }
    meetings[id] = meeting;
  }
}
