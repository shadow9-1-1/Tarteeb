import '../../../../core/firebase/repository_error_mapping.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/planning_document.dart';
import '../domain/planning_repository.dart';
import 'document_codec.dart';
import 'planning_document_store.dart';

Future<R> _read<R>(Future<R> Function() operation) async {
  try {
    return await operation().timeout(const Duration(seconds: 20));
  } catch (error) {
    throw mapRepositoryError(error is StoreRejection ? error.failure : error);
  }
}

Future<WriteAcknowledgement> _write(
  String id,
  Future<void> Function() operation,
) async {
  try {
    // A Future.timeout does not cancel a write, so never use one here.
    await operation();
    return WriteAcknowledgement(id);
  } catch (error) {
    throw mapRepositoryError(
      error is StoreRejection ? error.failure : error,
      writing: true,
    );
  }
}

class FirestoreModeRepository<T extends PlanningDocument>
    implements ModeRepository<T> {
  FirestoreModeRepository(this._store, this._codec);
  final PlanningDocumentStore _store;
  final DocumentCodec<T> _codec;
  @override
  String get ownerId => _store.ownerId;
  @override
  DocumentMetadata newMetadata() => _metadata(() => _store.newMetadata());
  @override
  Future<T?> fetch(String id, TaskMode mode) => _read(() async {
    final document = await _store.read(_codec, id);
    return document?.mode == mode ? document : null;
  });
  @override
  Future<List<T>> list(TaskMode mode) =>
      _read(() async => List.unmodifiable(await _store.list(_codec, mode)));
  @override
  Future<WriteAcknowledgement> create(T document) =>
      _write(document.metadata.id, () => _store.create(_codec, document));
  @override
  Future<WriteAcknowledgement> update(T document) =>
      _write(document.metadata.id, () => _store.update(_codec, document));
}

class FirestoreCourseResourceRepository
    extends FirestoreModeRepository<CourseResourceDocument>
    implements CourseResourceRepository {
  FirestoreCourseResourceRepository(PlanningDocumentStore store)
    : super(store, DocumentCodecs.courseResources);

  @override
  Future<List<CourseResourceDocument>> forCourse(String courseId) =>
      _read(() async {
        validateDocumentId(courseId);
        return List.unmodifiable(
          await _store.list(_codec, TaskMode.campus, courseId: courseId),
        );
      });
}

class FirestoreMeetingRepository
    extends FirestoreModeRepository<MeetingDocument>
    implements MeetingRepository {
  FirestoreMeetingRepository(PlanningDocumentStore store)
    : super(store, DocumentCodecs.meetings);

  @override
  Future<List<MeetingDocument>> forCourse(String courseId) => _read(() async {
    validateDocumentId(courseId);
    return List.unmodifiable(
      await _store.list(_codec, TaskMode.campus, courseId: courseId),
    );
  });
}

class FirestoreCourseFocusRepository
    extends FirestoreModeRepository<FocusDocument>
    implements CourseFocusRepository {
  FirestoreCourseFocusRepository(PlanningDocumentStore store)
    : super(store, DocumentCodecs.focus);

  @override
  Future<List<FocusDocument>> forCourse(String courseId) => _read(() async {
    validateDocumentId(courseId);
    return List.unmodifiable(
      await _store.list(_codec, TaskMode.campus, courseId: courseId),
    );
  });

  @override
  Future<List<FocusDocument>> forAssignments(Set<String> taskIds) => _read(
    () async {
      final ids = taskIds.toList(growable: false);
      for (final id in ids) {
        validateDocumentId(id);
      }
      // Keep each Firestore whereIn query bounded. Each batch is itself paged.
      const batchSize = 10;
      final runs = <FocusDocument>[];
      for (var offset = 0; offset < ids.length; offset += batchSize) {
        runs.addAll(
          await _store.list(
            _codec,
            TaskMode.campus,
            focusTaskIds: ids.skip(offset).take(batchSize).toList(),
          ),
        );
      }
      return List.unmodifiable(runs);
    },
  );
}

class FirestoreCalendarEventRepository
    extends FirestoreModeRepository<CalendarDocument>
    implements CalendarEventRepository {
  FirestoreCalendarEventRepository(PlanningDocumentStore store)
    : super(store, DocumentCodecs.calendar);

  @override
  Future<List<CalendarDocument>> exams() => _read(
    () async => List.unmodifiable(
      await _store.list(_codec, TaskMode.campus, examsOnly: true),
    ),
  );
}

class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository(this._store);
  final PlanningDocumentStore _store;
  @override
  String get ownerId => _store.ownerId;
  @override
  DocumentMetadata newMetadata() =>
      _metadata(() => _store.newMetadata(profile: true));
  @override
  Future<UserDocument?> fetch() =>
      _read(() => _store.read(DocumentCodecs.users, ownerId));
  @override
  Future<WriteAcknowledgement> create(UserDocument document) => _write(
    document.metadata.id,
    () => _store.create(DocumentCodecs.users, document),
  );
  @override
  Future<WriteAcknowledgement> update(UserDocument document) => _write(
    document.metadata.id,
    () => _store.update(DocumentCodecs.users, document),
  );
}

PlanningRepositories firestorePlanningRepositories(
  PlanningDocumentStore store,
) => PlanningRepositories(
  profile: FirestoreProfileRepository(store),
  tasks: FirestoreModeRepository(store, DocumentCodecs.tasks),
  courses: FirestoreModeRepository(store, DocumentCodecs.courses),
  courseResources: FirestoreCourseResourceRepository(store),
  meetings: FirestoreMeetingRepository(store),
  habits: FirestoreModeRepository(store, DocumentCodecs.habits),
  goals: FirestoreModeRepository(store, DocumentCodecs.goals),
  projects: FirestoreModeRepository(store, DocumentCodecs.projects),
  quickNotes: FirestoreModeRepository(store, DocumentCodecs.quickNotes),
  routines: FirestoreModeRepository(store, DocumentCodecs.routines),
  focus: FirestoreCourseFocusRepository(store),
  calendar: FirestoreCalendarEventRepository(store),
);

DocumentMetadata _metadata(DocumentMetadata Function() create) {
  try {
    return create();
  } catch (error) {
    throw mapRepositoryError(error is StoreRejection ? error.failure : error);
  }
}
