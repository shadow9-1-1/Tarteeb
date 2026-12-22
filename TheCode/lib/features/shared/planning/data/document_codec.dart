import 'package:cloud_firestore/cloud_firestore.dart';

import 'planning_document.dart';

/// Firestore uses Timestamp; portable examples/export JSON use canonical UTC ISO.
/// Document identity is always supplied separately from the document path.
final class DocumentCodec<T extends PlanningDocument> {
  const DocumentCodec._(this.kind);
  final DocumentKind kind;

  T fromFirestore(
    String id,
    String ownerId,
    Map<String, dynamic> data, {
    bool hasPendingWrites = false,
  }) => _decode(id, ownerId, data, json: false, pending: hasPendingWrites);

  T fromJson(String id, String ownerId, Map<String, dynamic> data) =>
      _decode(id, ownerId, data, json: true, pending: false);

  T _decode(
    String id,
    String ownerId,
    Map<String, dynamic> data, {
    required bool json,
    required bool pending,
  }) {
    if (data['schemaVersion'] != 1 ||
        data['schemaVersion'] is! int ||
        data['ownerId'] != ownerId ||
        !data.containsKey('createdAt') ||
        !data.containsKey('updatedAt')) {
      throw const FormatException(
        'Invalid schema version, owner or audit fields.',
      );
    }
    DateTime? time(Object? value, {bool audit = false}) {
      if (value == null && pending && audit) return null;
      if (!json && value is Timestamp && value.nanoseconds % 1000 == 0) {
        return value.toDate().toUtc();
      }
      if (json && value is String) {
        final parsed = DateTime.tryParse(value);
        if (parsed != null &&
            parsed.isUtc &&
            parsed.toIso8601String() == value) {
          return parsed;
        }
      }
      throw const FormatException(
        'Expected a resolved, microsecond UTC timestamp.',
      );
    }

    final metadata = DocumentMetadata(
      id: id,
      ownerId: ownerId,
      createdAt: time(data['createdAt'], audit: true),
      updatedAt: time(data['updatedAt'], audit: true),
    );
    final fields = Map<String, Object?>.from(data)
      ..remove('schemaVersion')
      ..remove('ownerId')
      ..remove('createdAt')
      ..remove('updatedAt');
    if (kind == DocumentKind.user) {
      // Missing legacy preferences are safe defaults, never identity/auth claims.
      for (final entry in const <String, Object?>{
        'defaultMode': 'campus',
        'theme': 'system',
        'timeZone': 'UTC',
        'notificationsEnabled': false,
      }.entries) {
        if (!fields.containsKey(entry.key)) fields[entry.key] = entry.value;
      }
    }
    for (final key in [
      'dueAt',
      'startsAt',
      'endsAt',
      'startedAt',
      'endedAt',
      'completedAt',
    ]) {
      if (fields.containsKey(key) && fields[key] != null) {
        fields[key] = time(fields[key]);
      }
    }
    return PlanningDocument.fromFields(metadata, kind, fields) as T;
  }

  Map<String, dynamic> toFirestore(T document) =>
      _encode(document, json: false);
  Map<String, dynamic> toJson(T document) => _encode(document, json: true);

  Map<String, dynamic> _encode(T document, {required bool json}) {
    if (document.kind != kind) {
      throw const FormatException('Wrong document codec.');
    }
    if (json && document.metadata.hasPendingTimestamps) {
      throw const FormatException(
        'Portable JSON requires resolved audit timestamps.',
      );
    }
    Object? encode(Object? value) => value is DateTime
        ? (json
              ? value.toUtc().toIso8601String()
              : Timestamp.fromDate(value.toUtc()))
        : value is List
        ? value.toList()
        : value;
    return {
      'schemaVersion': 1,
      'ownerId': document.metadata.ownerId,
      'createdAt': encode(document.metadata.createdAt),
      'updatedAt': encode(document.metadata.updatedAt),
      for (final field in document.fields.entries)
        field.key: encode(field.value),
    };
  }

  /// Adapter for typed Firestore reads. Writes must use OwnerDocumentStore so
  /// audit timestamps, authenticated scope and immutable metadata are enforced.
  T fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    final segments = snapshot.reference.path.split('/');
    final validPath = kind == DocumentKind.user
        ? segments.length == 2 && segments[0] == 'users'
        : segments.length == 4 &&
              segments[0] == 'users' &&
              segments[2] == kind.collection;
    final data = snapshot.data();
    if (!validPath || data == null) {
      throw const FormatException('Invalid or missing document.');
    }
    return fromFirestore(
      snapshot.id,
      segments[1],
      data,
      hasPendingWrites: snapshot.metadata.hasPendingWrites,
    );
  }
}

abstract final class DocumentCodecs {
  static const users = DocumentCodec<UserDocument>._(DocumentKind.user);
  static const tasks = DocumentCodec<TaskDocument>._(DocumentKind.task);
  static const courses = DocumentCodec<CourseDocument>._(DocumentKind.course);
  static const courseResources = DocumentCodec<CourseResourceDocument>._(
    DocumentKind.courseResource,
  );
  static const meetings = DocumentCodec<MeetingDocument>._(
    DocumentKind.meeting,
  );
  static const habits = DocumentCodec<HabitDocument>._(DocumentKind.habit);
  static const goals = DocumentCodec<GoalDocument>._(DocumentKind.goal);
  static const quickNotes = DocumentCodec<QuickNoteDocument>._(
    DocumentKind.quickNote,
  );
  static const projects = DocumentCodec<ProjectDocument>._(
    DocumentKind.project,
  );
  static const routines = DocumentCodec<RoutineDocument>._(
    DocumentKind.routine,
  );
  static const focus = DocumentCodec<FocusDocument>._(DocumentKind.focus);
  static const calendar = DocumentCodec<CalendarDocument>._(
    DocumentKind.calendar,
  );
  static const List<DocumentCodec<PlanningDocument>> all = [
    users,
    tasks,
    courses,
    courseResources,
    meetings,
    habits,
    goals,
    projects,
    quickNotes,
    routines,
    focus,
    calendar,
  ];
}
