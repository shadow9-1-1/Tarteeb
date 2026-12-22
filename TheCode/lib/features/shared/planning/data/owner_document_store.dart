import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../tasks/domain/task_mode.dart';
import 'document_codec.dart';
import 'planning_document.dart';
import 'planning_document_store.dart';
import '../../../../core/domain/repository_failure.dart';
import '../../../../core/state/paged_read.dart';

/// Owner-bound persistence boundary. Never accepts a destination owner/path.
/// App composition supplies a revocable login guard; rules remain the authority.
final class OwnerDocumentStore implements PlanningDocumentStore {
  OwnerDocumentStore({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    this._sessionIsCurrent,
  }) : _auth = auth,
       _firestore = firestore,
       ownerId =
           auth.currentUser?.uid ??
           (throw StoreRejection(
             'Authentication required.',
             FailureKind.unauthenticated,
           )) {
    if (auth.app.name != firestore.app.name) {
      throw StateError('Firebase app mismatch.');
    }
    validateDocumentId(ownerId);
  }
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final bool Function()? _sessionIsCurrent;
  bool get isSessionCurrent =>
      _auth.currentUser?.uid == ownerId && (_sessionIsCurrent?.call() ?? true);
  @override
  final String ownerId;

  void _confirmed(SnapshotMetadata metadata) {
    if (metadata.isFromCache || metadata.hasPendingWrites) {
      throw StoreRejection(
        'Server confirmation required.',
        FailureKind.conflict,
      );
    }
  }

  void _checkSession({bool afterWrite = false}) {
    if (!isSessionCurrent) {
      throw StoreRejection(
        'Authentication session changed.',
        FailureKind.unauthenticated,
        uncertain: afterWrite,
      );
    }
  }

  @override
  DocumentMetadata newMetadata({bool profile = false}) {
    _checkSession();
    return DocumentMetadata(
      // ID allocation is local, but keep even this reference under the owner.
      id: profile
          ? ownerId
          : _firestore.collection('users/$ownerId/tasks').doc().id,
      ownerId: ownerId,
    );
  }

  DocumentReference<Map<String, dynamic>> _reference(
    DocumentKind kind,
    String id,
  ) {
    _checkSession();
    validateDocumentId(id);
    if (kind == DocumentKind.user && id != ownerId) {
      throw StoreRejection('Profile owner mismatch.', FailureKind.forbidden);
    }
    return _firestore.doc(
      kind == DocumentKind.user
          ? 'users/$ownerId'
          : 'users/$ownerId/${kind.collection}/$id',
    );
  }

  @override
  Future<T?> read<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    String id,
  ) async {
    final snapshot = await _reference(
      codec.kind,
      id,
    ).get(const GetOptions(source: Source.server));
    _checkSession();
    _confirmed(snapshot.metadata);
    return snapshot.exists ? codec.fromSnapshot(snapshot, null) : null;
  }

  @override
  Future<List<T>> list<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    TaskMode mode, {
    String? courseId,
    List<String>? focusTaskIds,
    bool examsOnly = false,
  }) async {
    _checkSession();
    if (codec.kind == DocumentKind.user) {
      throw ArgumentError('Read the profile by ID.');
    }
    var scoped = _firestore
        .collection('users/$ownerId/${codec.kind.collection}')
        .where('mode', isEqualTo: mode.name)
        .where('archived', isEqualTo: false);
    if (courseId != null) {
      scoped = scoped.where('courseId', isEqualTo: courseId);
    }
    if (focusTaskIds != null) {
      scoped = scoped.where('taskId', whereIn: focusTaskIds);
    }
    if (examsOnly) {
      scoped = scoped.where('eventType', isEqualTo: 'exam');
    }
    return _pages(scoped, (doc) => codec.fromSnapshot(doc, null));
  }

  /// Both modes, including archived documents. Normal lists stay active-only.
  Future<List<PlanningDocument>> listForExport(
    DocumentCodec<PlanningDocument> codec,
  ) {
    if (codec.kind == DocumentKind.user) {
      throw ArgumentError('Read the profile by ID.');
    }
    return _pages(
      _firestore.collection('users/$ownerId/${codec.kind.collection}'),
      (doc) => codec.fromSnapshot(doc, null),
    );
  }

  Future<List<T>> listCourseFiles<T>(
    String courseId,
    T Function(String id, Map<String, dynamic> data) decode,
  ) {
    validateDocumentId(courseId);
    return _pages(
      _firestore.collection('users/$ownerId/courses/$courseId/materials'),
      (doc) {
        final data = doc.data();
        if (data['courseId'] != courseId ||
            data['mode'] != 'campus' ||
            data['ownerId'] != ownerId) {
          throw const FormatException('Invalid course file scope.');
        }
        return decode(doc.id, data);
      },
    );
  }

  Future<List<T>> listHabitCompletions<T>(
    String habitId,
    T Function(String date, Map<String, dynamic> data) decode,
  ) {
    validateDocumentId(habitId);
    return _pages(
      _firestore.collection('users/$ownerId/habits/$habitId/completions'),
      (doc) => decode(doc.id, doc.data()),
    );
  }

  Future<List<T>> _pages<T>(
    Query<Map<String, dynamic>> query,
    T Function(QueryDocumentSnapshot<Map<String, dynamic>>) decode,
  ) {
    return readAllPages<T, String>(
      checkSession: _checkSession,
      fetch: (cursor, limit) async {
        var page = query.orderBy(FieldPath.documentId).limit(limit);
        if (cursor != null) page = page.startAfter([cursor]);
        final snapshot = await page.get(
          const GetOptions(source: Source.server),
        );
        _checkSession();
        _confirmed(snapshot.metadata);
        return ReadPage(
          snapshot.docs.map((doc) {
            _confirmed(doc.metadata);
            return decode(doc);
          }).toList(),
          snapshot.docs.length == limit ? snapshot.docs.last.id : null,
        );
      },
    );
  }

  /// Read all targets before writing. Stable IDs make an acknowledged or
  /// interrupted import safe to repeat without replacing any local edits.
  Future<int> addCampusSchedule(
    List<CourseDocument> courses,
    List<MeetingDocument> meetings,
  ) async {
    _checkSession();
    final ids = courses.map((c) => c.metadata.id).toSet();
    final records = <PlanningDocument>[...courses, ...meetings];
    if (ids.isEmpty ||
        meetings.isEmpty ||
        ids.length != courses.length ||
        records.any(
          (d) =>
              d.metadata.ownerId != ownerId ||
              d.archived ||
              d.mode != TaskMode.campus ||
              !d.metadata.id.startsWith('ss_'),
        ) ||
        meetings.any((m) => !ids.contains(m.courseId)) ||
        meetings.map((m) => m.metadata.id).toSet().length != meetings.length) {
      throw StoreRejection('Invalid schedule scope.', FailureKind.invalidData);
    }
    final result = await _firestore.runTransaction<int>(
      (transaction) async {
        final missing = <PlanningDocument>[];
        for (final record in records) {
          _checkSession();
          final snapshot = await transaction.get(
            _reference(record.kind, record.metadata.id),
          );
          final stored = snapshot.data();
          if (stored == null) {
            missing.add(record);
          } else if (stored['ownerId'] != ownerId ||
              stored['mode'] != 'campus' ||
              stored['archived'] != false ||
              (record is MeetingDocument &&
                  stored['courseId'] != record.courseId)) {
            return -1;
          }
        }
        _checkSession();
        for (final record in missing) {
          final data = switch (record) {
            CourseDocument c => DocumentCodecs.courses.toFirestore(c),
            MeetingDocument m => DocumentCodecs.meetings.toFirestore(m),
            _ => throw const FormatException('Invalid schedule item.'),
          };
          data['createdAt'] = data['updatedAt'] = FieldValue.serverTimestamp();
          transaction.set(_reference(record.kind, record.metadata.id), data);
        }
        return missing.whereType<MeetingDocument>().length;
      },
      timeout: const Duration(seconds: 60),
      maxAttempts: 3,
    );
    _checkSession(afterWrite: true);
    if (result < 0) {
      throw StoreRejection(
        'An imported record is unavailable.',
        FailureKind.conflict,
      );
    }
    return result;
  }

  @override
  Future<void> create<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document,
  ) => _write(codec, document, create: true);

  @override
  Future<void> update<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document,
  ) => _write(codec, document, create: false);

  Future<void> _write<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document, {
    required bool create,
  }) async {
    _checkSession();
    if (document.metadata.ownerId != ownerId || document.kind != codec.kind) {
      throw StoreRejection(
        'Document owner or kind mismatch.',
        FailureKind.forbidden,
      );
    }
    final reference = _reference(codec.kind, document.metadata.id);
    // Return local rejections without queuing writes. Throwing them inside a
    // FlutterFire transaction can race the native error channel and lose their
    // type/message behind an unrelated "unknown" FirebaseException.
    final rejection = await _firestore.runTransaction<StateError?>(
      (transaction) async {
        if (!isSessionCurrent) {
          return StoreRejection(
            'Authentication session changed.',
            FailureKind.unauthenticated,
          );
        }
        final current = await transaction.get(reference);
        if (create == current.exists) {
          return StoreRejection(
            create ? 'Document already exists.' : 'Document not found.',
            create ? FailureKind.conflict : FailureKind.notFound,
          );
        }
        if (current.exists) {
          final T existing;
          try {
            existing = codec.fromSnapshot(current, null);
          } on FormatException {
            return StoreRejection(
              'Stored document does not match this schema.',
              FailureKind.invalidData,
            );
          }
          if (existing.mode != document.mode ||
              existing.metadata.createdAt != document.metadata.createdAt) {
            return StoreRejection(
              'Mode and creation time are immutable.',
              FailureKind.invalidData,
            );
          }
          if (codec.kind == DocumentKind.courseResource &&
              existing.fields['courseId'] != document.fields['courseId']) {
            return StoreRejection(
              'Cannot change the course.',
              FailureKind.invalidData,
            );
          }
          if ((codec.kind == DocumentKind.user ||
                  codec.kind == DocumentKind.courseResource ||
                  codec.kind == DocumentKind.course ||
                  codec.kind == DocumentKind.meeting ||
                  codec.kind == DocumentKind.habit ||
                  codec.kind == DocumentKind.goal ||
                  codec.kind == DocumentKind.routine ||
                  codec.kind == DocumentKind.quickNote ||
                  codec.kind == DocumentKind.project) &&
              existing.metadata.updatedAt != document.metadata.updatedAt) {
            return StoreRejection(
              'Document changed since it was loaded.',
              FailureKind.conflict,
            );
          }
        }
        for (final link in document.links) {
          if (!isSessionCurrent) {
            return StoreRejection(
              'Authentication session changed.',
              FailureKind.unauthenticated,
            );
          }
          final target = await transaction.get(_reference(link.kind, link.id));
          final data = target.data();
          if (data == null ||
              (document is QuickNoteDocument && data['archived'] != false) ||
              (link.kind == DocumentKind.project &&
                  data['archived'] != false &&
                  current.data()?['projectId'] != link.id) ||
              data['ownerId'] != ownerId ||
              data['mode'] != document.mode?.name) {
            return StoreRejection(
              'Link must exist in the same owner and mode.',
              FailureKind.conflict,
            );
          }
          if (document is FocusDocument &&
              link.kind == DocumentKind.calendar &&
              (data['eventType'] != 'studySession' ||
                  data['sourceType'] != 'course' ||
                  data['sourceId'] != document.courseId)) {
            return StoreRejection(
              'Study session does not match this course.',
              FailureKind.conflict,
            );
          }
          if ((codec.kind == DocumentKind.meeting ||
                  codec.kind == DocumentKind.courseResource ||
                  (document is CalendarDocument &&
                      (document.isExam || document.isStudySession)) ||
                  (create && codec.kind == DocumentKind.task)) &&
              link.kind == DocumentKind.course &&
              data['archived'] != false) {
            return StoreRejection(
              'An active course is required.',
              FailureKind.conflict,
            );
          }
        }
        if (!isSessionCurrent) {
          return StoreRejection(
            'Authentication session changed.',
            FailureKind.unauthenticated,
          );
        }
        final data = codec.toFirestore(document);
        data['createdAt'] = create
            ? FieldValue.serverTimestamp()
            : current.data()!['createdAt'];
        data['updatedAt'] = FieldValue.serverTimestamp();
        if (document is TaskDocument) {
          if (document.status.name != 'completed') {
            data['completedAt'] = null;
          } else if (current.exists &&
              current.data()!['status'] == 'completed' &&
              (!current.data()!.containsKey('repeat') ||
                  current.data()!['dueDate'] == document.dueDate)) {
            data['completedAt'] = current.data()!['completedAt'];
          } else {
            data['completedAt'] = FieldValue.serverTimestamp();
          }
        }
        transaction.set(reference, data);
        return null;
      },
      timeout: const Duration(seconds: 20),
      maxAttempts: 3,
    );
    if (rejection != null) throw rejection;
    _checkSession(afterWrite: true);
  }
}
