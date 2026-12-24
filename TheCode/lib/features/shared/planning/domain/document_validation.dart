part of 'planning_document.dart';

bool _zonesLoaded = false;

typedef _Validator = Object? Function(Object? value);

Never _invalid(String field) => throw FormatException('Invalid $field.');

String _text(Object? value, String field, int max, {bool empty = false}) {
  if (value is! String ||
      value.length > max ||
      (!empty && value.trim().isEmpty)) {
    _invalid(field);
  }
  return value;
}

DateTime _instant(Object? value, String field) {
  if (value is! DateTime ||
      value.toUtc().year < 1 ||
      value.toUtc().year > 9999) {
    _invalid(field);
  }
  return value.toUtc();
}

String _date(Object? value) {
  if (value is! String || validateDate(value, required: true) != null) {
    _invalid('local date');
  }
  return value;
}

String _zone(Object? value) {
  if (value is! String) _invalid('timeZone');
  if (!_zonesLoaded) {
    tz_data.initializeTimeZones();
    _zonesLoaded = true;
  }
  if (!tz.timeZoneDatabase.locations.containsKey(value)) _invalid('timeZone');
  return value;
}

Object? _optional(Object? value, _Validator check) =>
    value == null ? null : check(value);
String _id(Object? value) {
  if (value is! String) _invalid('reference ID');
  validateDocumentId(value);
  return value;
}

int _integer(Object? value, int min, int max) {
  if (value is! int || value < min || value > max) _invalid('integer');
  return value;
}

String _choice(Object? value, Iterable<String> choices) {
  if (value is! String || !choices.contains(value)) _invalid('enum');
  return value;
}

bool _boolean(Object? value) {
  if (value is! bool) _invalid('boolean');
  return value;
}

final gradeLabelPattern = RegExp(r'^[A-Z0-9][A-Z0-9+.-]{0,11}$');

String _grade(Object? value) {
  if (value is! String || !gradeLabelPattern.hasMatch(value)) _invalid('grade');
  return value;
}

Map<String, double> validateGradingScale(Object? value) {
  if (value is! Map || value.length < 2 || value.length > 16) {
    _invalid('grading scale');
  }
  final scale = <String, double>{};
  for (final entry in value.entries) {
    final points = entry.value;
    if (points is! num || !points.isFinite || points < 0 || points > 100) {
      _invalid('grade points');
    }
    scale[_grade(entry.key)] = points.toDouble();
  }
  if (!scale.values.any((points) => points > 0)) _invalid('grading scale');
  return Map.unmodifiable(scale);
}

List<int> _weekdays(Object? value) {
  if (value is! List || value.isEmpty || value.length > 7) _invalid('weekdays');
  final days = value.map((day) => _integer(day, 1, 7)).toList();
  if (days.toSet().length != days.length) _invalid('duplicate weekday');
  days.sort();
  return List<int>.unmodifiable(days);
}

List<String> _tags(Object? value) {
  if (value is! List || value.length > 10) _invalid('tags');
  final tags = value.map((tag) => _text(tag, 'tag', 32)).toList();
  if (tags.toSet().length != tags.length) _invalid('duplicate tag');
  return List<String>.unmodifiable(tags);
}

// Only absolute web links. Do not send credentials or custom schemes to
// an external app. Keep the original URL, including query and fragment.
final _webAddress = RegExp(
  r'^https?://[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*(?::[1-9][0-9]{0,4})?(?:[/?#][^\s\\\x00-\x1f\x7f]*)?$',
  caseSensitive: false,
);

bool validCourseUrl(String value) {
  if (value.length > 2048 || !_webAddress.hasMatch(value)) return false;
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.host.isNotEmpty &&
      uri.port > 0 &&
      uri.port <= 65535;
}

final _modeFields = <String, _Validator>{
  'mode': (v) => _choice(v, TaskMode.values.map((e) => e.name)),
  'archived': _boolean,
};

/// Explicit v1 allowlists: missing, extra and incorrectly typed fields fail.
final _schemas = <DocumentKind, Map<String, _Validator>>{
  DocumentKind.user: {
    'displayName': (v) => _text(v, 'displayName', 80),
    'timeZone': _zone,
    'defaultMode': (v) => _choice(v, TaskMode.values.map((e) => e.name)),
    'theme': (v) => _choice(v, ProfileTheme.values.map((e) => e.name)),
    'notificationsEnabled': _boolean,
  },
  DocumentKind.task: {
    ..._modeFields,
    'title': (v) => _text(v, 'title', 160),
    'notes': (v) => _text(v, 'notes', 10000, empty: true),
    'status': (v) => _choice(v, TaskStatus.values.map((e) => e.name)),
    'priority': (v) => _choice(v, TaskPriority.values.map((e) => e.name)),
    'dueAt': (v) => _optional(v, (v) => _instant(v, 'dueAt')),
    'dueDate': (v) => _optional(v, _date),
    'startsAt': (v) => _optional(v, (v) => _instant(v, 'startsAt')),
    'endsAt': (v) => _optional(v, (v) => _instant(v, 'endsAt')),
    'estimatedMinutes': (v) => _optional(v, (v) => _integer(v, 1, 1440)),
    'category': (v) => _optional(v, (v) => _text(v, 'category', 80)),
    'tags': _tags,
    'courseId': (v) => _optional(v, _id),
  },
  DocumentKind.course: {
    ..._modeFields,
    'code': (v) => _text(v, 'code', 24),
    'title': (v) => _text(v, 'title', 160),
    'term': (v) => _text(v, 'term', 80),
    'instructor': (v) => _text(v, 'instructor', 120, empty: true),
    'room': (v) => _text(v, 'room', 80, empty: true),
    'color': (v) {
      if (v is! String || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(v)) {
        _invalid('color');
      }
      return v;
    },
    'credits': (v) {
      if (v == null) return null;
      if (v is! num || !v.isFinite || v < 0 || v > 30) _invalid('credits');
      return v.toDouble();
    },
  },
  DocumentKind.courseResource: {
    ..._modeFields,
    'courseId': _id,
    'url': (v) => _optional(v, (url) {
      if (url is! String || !validCourseUrl(url)) _invalid('resource URL');
      return url;
    }),
    'notes': (v) => _text(v, 'notes', 10000, empty: true),
  },
  DocumentKind.meeting: {
    ..._modeFields,
    'courseId': _id,
    'title': (v) => _text(v, 'title', 160),
    'kind': (v) => _choice(v, MeetingKind.values.map((e) => e.name)),
    'weekday': (v) => _integer(v, 1, 7),
    'startMinute': (v) => _integer(v, 0, 1439),
    'endMinute': (v) => _integer(v, 1, 1440),
    'timeZone': _zone,
    'validFrom': _date,
    'validUntil': _date,
    'room': (v) => _text(v, 'room', 80, empty: true),
  },
  DocumentKind.habit: {
    ..._modeFields,
    'title': (v) => _text(v, 'title', 160),
    'notes': (v) => _text(v, 'notes', 10000, empty: true),
    'weekdays': _weekdays,
    'reminderMinute': (v) => _optional(v, (v) => _integer(v, 0, 1439)),
    'timeZone': _zone,
    'startDate': _date,
  },
  DocumentKind.quickNote: {
    ..._modeFields,
    'body': (v) => _text(v, 'body', QuickNoteDocument.maxLength),
    'taskId': (v) => _optional(v, _id),
  },
  DocumentKind.project: {
    ..._modeFields,
    'title': (v) => _text(v, 'title', 160),
  },
  DocumentKind.routine: {
    ..._modeFields,
    'title': (v) => _text(v, 'title', 160),
    'type': (v) => _choice(v, RoutineType.values.map((e) => e.name)),
    'progressDate': _date,
    'steps': (v) {
      final steps = TaskChecklist.fromFields(v);
      if (steps.items.isEmpty) _invalid('empty routine');
      return steps.toFields();
    },
  },
  DocumentKind.goal: {
    ..._modeFields,
    'title': (v) => _text(v, 'title', 160),
    'description': (v) => _text(v, 'description', 10000),
    'targetDate': _date,
    'milestones': (v) => TaskChecklist.fromFields(v).toFields(),
  },
  DocumentKind.focus: {
    ..._modeFields,
    'startedAt': (v) => _instant(v, 'startedAt'),
    'endedAt': (v) => _instant(v, 'endedAt'),
    'durationSeconds': (v) => _integer(v, 1, 86400),
    'taskId': (v) => _optional(v, _id),
    'courseId': (v) => _optional(v, _id),
  },
  DocumentKind.calendar: {
    ..._modeFields,
    'title': (v) => _text(v, 'title', 160),
    'notes': (v) => _text(v, 'notes', 10000, empty: true),
    'startsAt': (v) => _instant(v, 'startsAt'),
    'endsAt': (v) => _instant(v, 'endsAt'),
    'timeZone': _zone,
    'sourceType': (v) => _optional(
      v,
      (v) => _choice(v, CalendarSource.values.map((e) => e.name)),
    ),
    'sourceId': (v) => _optional(v, _id),
  },
};

Map<String, Object?> _validateFields(
  DocumentKind kind,
  Map<String, Object?> fields,
) {
  final schema = {
    ..._schemas[kind]!,
    if (kind == DocumentKind.project) ...{
      if (fields.containsKey('group')) 'group': (v) => _text(v, 'group', 80),
      if (fields.containsKey('description'))
        'description': (v) => _text(v, 'description', 10000, empty: true),
      if (fields.containsKey('symbol')) 'symbol': (v) => _integer(v, 0, 4),
      if (fields.containsKey('startDate')) 'startDate': _date,
      if (fields.containsKey('endDate')) 'endDate': _date,
    },
    if (kind == DocumentKind.user && fields.containsKey('gradingScale'))
      'gradingScale': validateGradingScale,
    if (kind == DocumentKind.course && fields.containsKey('grade'))
      'grade': _grade,
    if (kind == DocumentKind.calendar && fields.containsKey('eventType')) ...{
      'eventType': (v) => _choice(v, const ['exam', 'studySession']),
      'durationMinutes': (v) =>
          v is int && v > 0 ? v : _invalid('durationMinutes'),
      if (fields['eventType'] == 'exam')
        'location': (v) =>
            _text(v, 'location', CalendarDocument.maxLocationLength),
    },
    if (kind == DocumentKind.focus && fields.containsKey('studySessionId'))
      'studySessionId': _id,
    if (kind == DocumentKind.task && fields.containsKey('completedAt'))
      'completedAt': (v) => _optional(v, (v) => _instant(v, 'completedAt')),
    if (kind == DocumentKind.task && fields.containsKey('projectId'))
      'projectId': _id,
    if (kind == DocumentKind.task && fields.containsKey('repeat'))
      'repeat': (v) => TaskRepeat.fromFields(v).toFields(),
    if (kind == DocumentKind.task && fields.containsKey('checklist'))
      'checklist': (v) => TaskChecklist.fromFields(v).toFields(),
    if (kind == DocumentKind.task && fields.containsKey('subtasks'))
      'subtasks': (v) => TaskChecklist.fromFields(v).toFields(),
    // Additive v1 field: legacy profiles must explicitly choose on next login.
    if (kind == DocumentKind.user && fields.containsKey('defaultModeSelected'))
      'defaultModeSelected': _boolean,
    if (kind == DocumentKind.user && fields.containsKey('lastMode'))
      'lastMode': (v) => _choice(v, TaskMode.values.map((e) => e.name)),
    if (kind == DocumentKind.user && fields.containsKey('focusSettings'))
      'focusSettings': (v) => Map<String, Object?>.unmodifiable(
        ProfilePreferences.focusFields(ProfilePreferences.focusFromFields(v)),
      ),
  };
  if (fields.length != schema.length ||
      !fields.keys.every(schema.containsKey)) {
    throw const FormatException('Missing or unknown schema fields.');
  }
  final values = {
    for (final entry in schema.entries)
      entry.key: entry.value(fields[entry.key]),
  };
  if (kind == DocumentKind.project &&
      values['startDate'] != null &&
      values['endDate'] != null &&
      (values['endDate'] as String).compareTo(values['startDate'] as String) <
          0) {
    _invalid('project dates');
  }
  final mode = values['mode'];
  if ((kind == DocumentKind.course || kind == DocumentKind.meeting) &&
          mode != 'campus' ||
      (kind == DocumentKind.habit ||
              kind == DocumentKind.goal ||
              kind == DocumentKind.project ||
              kind == DocumentKind.quickNote ||
              kind == DocumentKind.routine ||
              values.containsKey('projectId')) &&
          mode != 'personal' ||
      values['courseId'] != null && mode != 'campus') {
    _invalid('mode');
  }
  void interval(String start, String end, {bool optional = false}) {
    final a = values[start] as DateTime?;
    final b = values[end] as DateTime?;
    if (optional && a == null && b == null) return;
    if (a == null || b == null || validateTimeInterval(a, b) != null) {
      _invalid('time interval');
    }
  }

  switch (kind) {
    case DocumentKind.task:
      if (values.containsKey('repeat')) {
        final rule = TaskRepeat.fromFields(values['repeat']);
        final day = values['dueDate'];
        if (mode != 'personal' ||
            day is! String ||
            !rule.schedule.includes(day) ||
            rule.completed.contains(day) != (values['status'] == 'completed')) {
          _invalid('Personal repeat rule');
        }
      }
      if (values['completedAt'] != null && values['status'] != 'completed') {
        _invalid('completion timestamp');
      }
      if (values.containsKey('checklist') && mode != 'personal') {
        _invalid('Personal checklist mode');
      }
      if (values.containsKey('subtasks') &&
          (mode != 'campus' || values['courseId'] == null)) {
        _invalid('assignment subtasks');
      }
      interval('startsAt', 'endsAt', optional: true);
      if (values['dueAt'] != null && values['dueDate'] != null) {
        _invalid('due date alternatives');
      }
    case DocumentKind.courseResource:
      if (values['url'] == null &&
          (values['notes']! as String).trim().isEmpty) {
        _invalid('empty resource');
      }
    case DocumentKind.meeting:
      if ((values['endMinute']! as int) <= (values['startMinute']! as int) ||
          (values['validUntil']! as String).compareTo(
                values['validFrom']! as String,
              ) <
              0) {
        _invalid('meeting range');
      }
    case DocumentKind.focus:
      interval('startedAt', 'endedAt');
      if (values['studySessionId'] != null && values['courseId'] == null) {
        _invalid('study session course');
      }
      if ((values['durationSeconds']! as int) >
              (values['endedAt']! as DateTime)
                  .difference(values['startedAt']! as DateTime)
                  .inSeconds ||
          values['taskId'] != null && values['courseId'] != null) {
        _invalid('focus duration or link');
      }
    case DocumentKind.calendar:
      interval('startsAt', 'endsAt');
      if (values['eventType'] != null) {
        if (values['eventType'] == 'studySession') {
          _integer(values['durationMinutes'], 1, 180);
        }
        final span = (values['endsAt']! as DateTime).difference(
          values['startsAt']! as DateTime,
        );
        if (values['sourceType'] != 'course' ||
            span.inMinutes != values['durationMinutes'] ||
            span != Duration(minutes: span.inMinutes)) {
          _invalid('event course or duration');
        }
      }
      if ((values['sourceType'] == null) != (values['sourceId'] == null)) {
        _invalid('calendar link');
      }
      if (['course', 'meeting'].contains(values['sourceType']) &&
              mode != 'campus' ||
          values['sourceType'] == 'habit' && mode != 'personal') {
        _invalid('calendar source mode');
      }
    default:
      break;
  }
  return values;
}
