import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/firebase/repository_error_mapping.dart';
import '../../shared/planning/data/document_codec.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../domain/habit_completion.dart';

class FirebaseHabitCompletionRepository implements HabitCompletionRepository {
  FirebaseHabitCompletionRepository({
    required this.auth,
    required this.firestore,
    required this.ownerId,
    required this.sessionIsCurrent,
  });
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  @override
  final String ownerId;
  final bool Function() sessionIsCurrent;

  void _check() {
    if (!sessionIsCurrent() || auth.currentUser?.uid != ownerId) {
      throw const RepositoryFailure(FailureKind.unauthenticated);
    }
  }

  DocumentReference<Map<String, dynamic>> _habit(String id) {
    validateDocumentId(id);
    return firestore.doc('users/$ownerId/habits/$id');
  }

  CollectionReference<Map<String, dynamic>> _completions(String habitId) {
    validateDocumentId(habitId);
    return firestore.collection('users/$ownerId/habits/$habitId/completions');
  }

  HabitCompletion _decode(
    String habitId,
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    if (data['schemaVersion'] != 1 ||
        data['ownerId'] != ownerId ||
        data['habitId'] != habitId ||
        data['mode'] != 'personal' ||
        data['date'] != doc.id ||
        data['completed'] is! bool ||
        data['createdAt'] is! Timestamp ||
        data['updatedAt'] is! Timestamp ||
        doc.metadata.hasPendingWrites ||
        doc.metadata.isFromCache) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
    return HabitCompletion(
      ownerId: ownerId,
      habitId: habitId,
      date: doc.id,
      timeZone: data['timeZone'] as String,
      completed: data['completed'] as bool,
    );
  }

  @override
  Future<List<HabitCompletion>> list(String habitId) async {
    try {
      _check();
      final snapshot = await _completions(habitId)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 20));
      _check();
      return List.unmodifiable(
        snapshot.docs.map((doc) => _decode(habitId, doc)),
      );
    } catch (error) {
      throw mapRepositoryError(error);
    }
  }

  @override
  Future<void> setCompleted(
    HabitDocument habit,
    String date,
    bool completed, {
    required DateTime now,
  }) async {
    try {
      _check();
      if (habit.metadata.ownerId != ownerId) {
        throw const RepositoryFailure(FailureKind.forbidden);
      }
      // Validate the path even for undo. The transaction revalidates the latest schedule.
      HabitCompletion(
        ownerId: ownerId,
        habitId: habit.metadata.id,
        date: date,
        timeZone: habit.timeZone,
        completed: completed,
      );
      final parent = _habit(habit.metadata.id);
      final record = _completions(habit.metadata.id).doc(date);
      final failure = await firestore.runTransaction<FailureKind?>((tx) async {
        if (!sessionIsCurrent() || auth.currentUser?.uid != ownerId) {
          return FailureKind.unauthenticated;
        }
        final savedHabit = await tx.get(parent);
        if (!savedHabit.exists) return FailureKind.notFound;
        final current = DocumentCodecs.habits.fromFirestore(
          habit.metadata.id,
          ownerId,
          savedHabit.data()!,
        );
        if (current.metadata.updatedAt != habit.metadata.updatedAt) {
          return FailureKind.conflict;
        }
        if (current.archived ||
            (completed &&
                HabitProgress.dateError(current, date, now) != null)) {
          return FailureKind.invalidData;
        }
        final old = await tx.get(record);
        if (!sessionIsCurrent() || auth.currentUser?.uid != ownerId) {
          return FailureKind.unauthenticated;
        }
        if (old.data()?['completed'] == completed ||
            (!completed && !old.exists)) {
          return null;
        }
        tx.set(record, {
          'schemaVersion': 1,
          'ownerId': ownerId,
          'habitId': habit.metadata.id,
          'mode': 'personal',
          'date': date,
          'completed': completed,
          'timeZone': old.data()?['timeZone'] ?? current.timeZone,
          'createdAt': old.data()?['createdAt'] ?? FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return null;
      });
      _check();
      if (failure != null) throw RepositoryFailure(failure);
    } catch (error) {
      throw mapRepositoryError(error, writing: true);
    }
  }
}
