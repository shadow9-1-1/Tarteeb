import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/domain/field_validation.dart';

import '../../../../core/domain/repository_failure.dart';
import '../../../../core/firebase/repository_error_mapping.dart';
import '../../calendar/domain/task_suggestion.dart';
import '../../planning/data/document_codec.dart';
import '../../planning/data/owner_document_store.dart';
import '../../planning/data/planning_document_store.dart';
import '../../planning/domain/planning_document.dart';
import '../../registration/domain/registration_repository.dart';
import '../domain/task.dart';
import '../domain/task_mode.dart';
import '../domain/task_repository.dart';

/// UI task edits patch editable fields; other planning/link metadata is retained.
class FirebaseTaskRepository implements TaskRepository {
  FirebaseTaskRepository({
    required this.auth,
    required this.firestore,
    required this.accounts,
    bool Function()? sessionIsCurrent,
  }) : store = OwnerDocumentStore(
         auth: auth,
         firestore: firestore,
         sessionIsCurrent: sessionIsCurrent,
       );
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  final RegistrationRepository accounts;
  final OwnerDocumentStore store;
  bool get _current =>
      accounts.readyOwnerId == store.ownerId && store.isSessionCurrent;
  void _check({bool afterWrite = false}) {
    if (!_current) {
      throw RepositoryFailure(
        FailureKind.unauthenticated,
        writeMayHaveCommitted: afterWrite,
      );
    }
  }

  Future<T> _run<T>(Future<T> Function() action, {bool writing = false}) async {
    try {
      _check();
      final result = await action();
      _check(afterWrite: writing);
      return result;
    } catch (error) {
      throw mapRepositoryError(
        error is StoreRejection ? error.failure : error,
        writing: writing,
      );
    }
  }

  @override
  Future<List<Task>> fetchTasks(TaskMode mode) => _run(() async {
    final documents = await store
        .list(DocumentCodecs.tasks, mode)
        .timeout(const Duration(seconds: 20));
    final tasks = documents.map((d) => d.toDomain()).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    return List.unmodifiable(tasks);
  });
  @override
  Future<Task> createTask({
    required TaskMode mode,
    required String title,
    String notes = '',
    TaskPriority priority = TaskPriority.normal,
    TaskStatus status = TaskStatus.toDo,
    String? dueDate,
    TaskRepeat? repeat,
    DateTime? startsAt,
    DateTime? endsAt,
    TaskChecklist checklist = const TaskChecklist.empty(),
    TaskAttributes attributes = const TaskAttributes.empty(),
  }) => _run(() async {
    final document = TaskDocument(
      metadata: store.newMetadata(),
      mode: mode,
      title: title.trim(),
      notes: notes.trim(),
      priority: priority,
      status: status,
      dueDate: dueDate,
      repeat: repeat,
      startsAt: startsAt,
      endsAt: endsAt,
      checklist: checklist,
      category: attributes.category,
      tags: attributes.tags,
      estimatedMinutes: attributes.estimatedMinutes,
    );
    await store.create(DocumentCodecs.tasks, document);
    if (status == TaskStatus.completed || repeat != null) {
      return (await store.read(
        DocumentCodecs.tasks,
        document.metadata.id,
      ))!.toDomain();
    }
    return document.toDomain();
  }, writing: true);
  @override
  Future<Task> updateTask(Task task, {TaskChecklist? expectedChecklist}) =>
      _mutate(
        task.id,
        task.mode,
        edit: task,
        expectedChecklist: expectedChecklist,
      );

  @override
  Future<Task> setChecklistItem({
    TaskMode mode = TaskMode.personal,
    required String id,
    required String itemId,
    required bool completed,
  }) => _mutate(id, mode, itemId: itemId, itemCompleted: completed);

  @override
  Future<Task> setPersonalProject({
    required String id,
    required String? expectedProjectId,
    required String? projectId,
  }) => _mutate(id, TaskMode.personal, project: (expectedProjectId, projectId));

  @override
  Future<void> applySuggestion(TaskSuggestion suggestion) async {
    if (suggestion.ownerId != store.ownerId) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    await _mutate(
      suggestion.task.id,
      suggestion.task.mode,
      schedule: (suggestion.start, suggestion.end),
      suggestion: suggestion,
    );
  }

  @override
  Future<Task> setPersonalSchedule({
    required String id,
    required DateTime? start,
    required DateTime? end,
  }) => _mutate(id, TaskMode.personal, schedule: (start, end));

  @override
  Future<Task> setTaskStatus({
    required String id,
    required TaskMode mode,
    required TaskStatus status,
  }) => _mutate(id, mode, status: status);

  @override
  Future<void> deleteTask(Task task) async {
    await _mutate(task.id, task.mode, deleting: true);
  }

  Future<Task> _mutate(
    String id,
    TaskMode mode, {
    Task? edit,
    bool deleting = false,
    TaskStatus? status,
    TaskChecklist? expectedChecklist,
    String? itemId,
    bool? itemCompleted,
    (DateTime?, DateTime?)? schedule,
    TaskSuggestion? suggestion,
    (String?, String?)? project,
  }) => _run(() async {
    validateDocumentId(id);
    final reference = firestore.doc('users/${store.ownerId}/tasks/$id');
    final result = await firestore.runTransaction<Object>(
      (transaction) async {
        if (!_current) {
          return const RepositoryFailure(FailureKind.unauthenticated);
        }
        final snapshot = await transaction.get(reference);
        if (!_current) {
          return const RepositoryFailure(FailureKind.unauthenticated);
        }
        if (!snapshot.exists) {
          return const RepositoryFailure(FailureKind.notFound);
        }
        final TaskDocument updated;
        try {
          final current = DocumentCodecs.tasks.fromSnapshot(snapshot, null);
          if (current.mode != mode || current.archived) {
            return const RepositoryFailure(FailureKind.notFound);
          }
          if (project != null) {
            final (expected, destination) = project;
            if (current.projectId == destination) return current.toDomain();
            if (current.projectId != expected) {
              return const RepositoryFailure(FailureKind.conflict);
            }
            if (destination != null) {
              validateDocumentId(destination);
              final target = await transaction.get(
                firestore.doc('users/${store.ownerId}/projects/$destination'),
              );
              if (!_current) {
                return const RepositoryFailure(FailureKind.unauthenticated);
              }
              if (!target.exists ||
                  DocumentCodecs.projects.fromSnapshot(target, null).archived) {
                return const RepositoryFailure(FailureKind.notFound);
              }
            }
            transaction.update(reference, {
              'projectId': destination ?? FieldValue.delete(),
              'updatedAt': FieldValue.serverTimestamp(),
            });
            return current.toDomain().copyWith(
              projectId: destination,
              clearProject: destination == null,
            );
          }
          if (schedule != null) {
            if (suggestion != null && !suggestion.matches(current.toDomain())) {
              return const RepositoryFailure(FailureKind.conflict);
            }
            final (start, end) = schedule;
            if (validateTimeInterval(start, end) != null) {
              return const RepositoryFailure(FailureKind.invalidData);
            }
            if (current.startsAt != start || current.endsAt != end) {
              transaction.update(reference, {
                'startsAt': start == null ? null : Timestamp.fromDate(start),
                'endsAt': end == null ? null : Timestamp.fromDate(end),
                'updatedAt': FieldValue.serverTimestamp(),
              });
            }
            return current.toDomain().copyWith(
              startsAt: start?.toUtc(),
              endsAt: end?.toUtc(),
              clearInterval: start == null,
            );
          }
          if (itemId != null) {
            final items = current.checklist.items;
            if (!items.any((item) => item.id == itemId)) {
              return const RepositoryFailure(FailureKind.notFound);
            }
            final checklist = TaskChecklist(
              items.map(
                (item) => item.id == itemId
                    ? item.copyWith(isCompleted: itemCompleted)
                    : item,
              ),
            );
            if (!current.checklist.sameItems(checklist.items)) {
              transaction.update(reference, {
                current.stepField: checklist.toFields(),
                'updatedAt': FieldValue.serverTimestamp(),
              });
            }
            return current.toDomain().copyWith(checklist: checklist);
          }
          if (status != null) {
            if (current.status != status) {
              transaction.update(reference, {
                'status': status.name,
                if (current.repeat case final rule?)
                  'repeat': rule
                      .record(current.dueDate!, status == TaskStatus.completed)
                      .toFields(),
                'completedAt': status == TaskStatus.completed
                    ? FieldValue.serverTimestamp()
                    : null,
                'updatedAt': FieldValue.serverTimestamp(),
              });
            }
            return current.toDomain().copyWith(status: status);
          }
          if (deleting) {
            transaction.update(reference, {
              'archived': true,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            return current.toDomain();
          }
          final task = edit!;
          if ((task.repeat != null || current.repeat != null) &&
              task.revision != current.metadata.updatedAt) {
            return const RepositoryFailure(FailureKind.conflict);
          }
          final rollover =
              current.repeat != null && task.dueDate != current.dueDate;
          final previous = rollover && task.dueDate != null
              ? current.onDay(task.dueDate!)
              : current;
          if (expectedChecklist != null &&
              !previous.checklist.sameItems(expectedChecklist.items) &&
              !previous.checklist.sameItems(task.checklist.items)) {
            return const RepositoryFailure(FailureKind.conflict);
          }
          if (mode == TaskMode.campus &&
              (expectedChecklist != null || task.checklist.items.isNotEmpty) &&
              (current.courseId == null || current.courseId != task.courseId)) {
            return const RepositoryFailure(FailureKind.invalidData);
          }
          updated = PlanningDocument.fromFields(
            current.metadata,
            DocumentKind.task,
            {
              ...(Map.of(current.fields)..remove('repeat')),
              if (task.repeat != null) 'repeat': task.repeat!.toFields(),
              'title': task.title.trim(),
              'notes': task.notes.trim(),
              'category': task.category,
              'tags': task.tags,
              'estimatedMinutes': task.estimatedMinutes,
              'priority': task.priority.name,
              'status': task.status.name,
              'completedAt':
                  task.status == TaskStatus.completed &&
                      current.status == TaskStatus.completed &&
                      !rollover
                  ? current.completedAt
                  : null,
              'dueDate': task.dueDate,
              'dueAt': task.dueAt,
              'startsAt': task.startsAt,
              'endsAt': task.endsAt,
              if (expectedChecklist != null || rollover)
                current.stepField: task.checklist.toFields(),
            },
          ) as TaskDocument;
        } on FormatException {
          return const RepositoryFailure(FailureKind.invalidData);
        }
        transaction.update(reference, {
          'title': updated.title,
          'notes': updated.notes,
          'category': updated.category,
          'tags': updated.tags,
          'estimatedMinutes': updated.estimatedMinutes,
          'priority': updated.priority.name,
          'status': updated.status.name,
          if (updated.repeat != null)
            'repeat': updated.repeat!.toFields()
          else if (snapshot.data()!.containsKey('repeat'))
            'repeat': FieldValue.delete(),
          if (snapshot.data()!['status'] != updated.status.name ||
              snapshot.data()!.containsKey('repeat') &&
                  updated.dueDate != snapshot.data()!['dueDate'])
            'completedAt': updated.status == TaskStatus.completed
                ? FieldValue.serverTimestamp()
                : null,
          'dueDate': updated.dueDate,
          'dueAt': updated.dueAt == null
              ? null
              : Timestamp.fromDate(updated.dueAt!),
          'updatedAt': FieldValue.serverTimestamp(),
          'startsAt': updated.startsAt == null
              ? null
              : Timestamp.fromDate(updated.startsAt!),
          'endsAt': updated.endsAt == null
              ? null
              : Timestamp.fromDate(updated.endsAt!),
          if (expectedChecklist != null ||
              snapshot.data()!.containsKey('repeat') &&
                  updated.dueDate != snapshot.data()!['dueDate'])
            updated.stepField: updated.checklist.toFields(),
        });
        return updated.toDomain();
      },
      timeout: const Duration(seconds: 20),
      maxAttempts: 3,
    );
    if (result is RepositoryFailure) throw result;
    if ((result as Task).repeat != null ||
        result.isCompleted && result.completedAt == null) {
      return (await store.read(DocumentCodecs.tasks, id))!.toDomain();
    }
    return result;
  }, writing: true);
}
