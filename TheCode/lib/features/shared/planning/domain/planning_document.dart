import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../tasks/domain/task.dart';
import '../../../../core/domain/field_validation.dart';
import '../../tasks/domain/task_mode.dart';
import '../../settings/domain/profile_preferences.dart';

part 'document_types.dart';
part 'document_validation.dart';

enum DocumentKind {
  user('users'),
  task('tasks'),
  course('courses'),
  courseResource('courseResources'),
  meeting('meetings'),
  habit('habits'),
  goal('goals'),
  project('projects'),
  quickNote('quickNotes'),
  routine('routines'),
  focus('focusSessions'),
  calendar('calendarEvents');

  const DocumentKind(this.collection);
  final String collection;
}

enum MeetingKind { lecture, lab, tutorial }

enum RoutineType {
  morning('Morning'),
  evening('Evening'),
  custom('Custom');

  const RoutineType(this.label);
  final String label;
}

enum ProfileTheme { system, light, dark }

enum CalendarSource { task, course, meeting, habit }

/// Identity comes from the document path. Audit times are null only for a new
/// draft or an explicitly decoded snapshot with pending server timestamps.
final class DocumentMetadata {
  DocumentMetadata({
    required this.id,
    required this.ownerId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : createdAt = createdAt?.toUtc(),
       updatedAt = updatedAt?.toUtc() {
    validateDocumentId(id);
    validateDocumentId(ownerId);
    if (createdAt != null) _instant(createdAt, 'createdAt');
    if (updatedAt != null) _instant(updatedAt, 'updatedAt');
    if (createdAt != null &&
        updatedAt != null &&
        updatedAt.isBefore(createdAt)) {
      throw const FormatException('updatedAt precedes createdAt.');
    }
  }
  final String id, ownerId;
  final DateTime? createdAt, updatedAt;
  bool get hasPendingTimestamps => createdAt == null || updatedAt == null;
}

/// SDK-independent planning models, separate from the Phase 1 display fixtures.
/// Constructors and decoders share validation; all collections are immutable.
sealed class PlanningDocument {
  PlanningDocument(this.metadata, this.kind, Map<String, Object?> fields)
    : _fields = Map.unmodifiable(_validateFields(kind, fields)) {
    if (kind == DocumentKind.user && metadata.id != metadata.ownerId) {
      throw const FormatException('Profile ID must equal its owner.');
    }
  }
  final DocumentMetadata metadata;
  final DocumentKind kind;
  final Map<String, Object?> _fields;
  Map<String, Object?> get fields => _fields;
  factory PlanningDocument.fromFields(
    DocumentMetadata metadata,
    DocumentKind kind,
    Map<String, Object?> fields,
  ) => switch (kind) {
    DocumentKind.user => UserDocument._decoded(metadata, fields),
    DocumentKind.task => TaskDocument._decoded(metadata, fields),
    DocumentKind.course => CourseDocument._decoded(metadata, fields),
    DocumentKind.courseResource => CourseResourceDocument._decoded(
      metadata,
      fields,
    ),
    DocumentKind.meeting => MeetingDocument._decoded(metadata, fields),
    DocumentKind.habit => HabitDocument._decoded(metadata, fields),
    DocumentKind.goal => GoalDocument._decoded(metadata, fields),
    DocumentKind.project => ProjectDocument._decoded(metadata, fields),
    DocumentKind.quickNote => QuickNoteDocument._decoded(metadata, fields),
    DocumentKind.routine => RoutineDocument._decoded(metadata, fields),
    DocumentKind.focus => FocusDocument._decoded(metadata, fields),
    DocumentKind.calendar => CalendarDocument._decoded(metadata, fields),
  };
  TaskMode? get mode => _fields['mode'] == null
      ? null
      : TaskMode.values.byName(_fields['mode']! as String);
  bool get archived => _fields['archived'] as bool? ?? false;

  /// Same-owner relative links; callers never supply arbitrary Firestore paths.
  List<({DocumentKind kind, String id})> get links {
    final result = <({DocumentKind kind, String id})>[];
    for (final link in const {
      'courseId': DocumentKind.course,
      'projectId': DocumentKind.project,
      'taskId': DocumentKind.task,
      'studySessionId': DocumentKind.calendar,
    }.entries) {
      final id = _fields[link.key];
      if (id is String) result.add((kind: link.value, id: id));
    }
    if (this case CalendarDocument(:final sourceType, :final sourceId)
        when sourceType != null && sourceId != null) {
      result.add((
        kind: switch (sourceType) {
          CalendarSource.task => DocumentKind.task,
          CalendarSource.course => DocumentKind.course,
          CalendarSource.meeting => DocumentKind.meeting,
          CalendarSource.habit => DocumentKind.habit,
        },
        id: sourceId,
      ));
    }
    return List.unmodifiable(result);
  }
}

void validateDocumentId(String value) {
  if (value.isEmpty ||
      value.runes.length > 128 ||
      value.trim() != value ||
      value == '.' ||
      value == '..' ||
      RegExp(r'[/\x00-\x1f]').hasMatch(value) ||
      RegExp(r'^__.*__$').hasMatch(value)) {
    throw const FormatException('Invalid document ID.');
  }
}
