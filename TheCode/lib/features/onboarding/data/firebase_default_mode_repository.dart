import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../shared/planning/data/document_codec.dart';
import '../../shared/planning/data/owner_document_store.dart';
import '../../shared/registration/domain/registration_repository.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/default_mode_repository.dart';

class FirebaseDefaultModeRepository implements DefaultModeRepository {
  FirebaseDefaultModeRepository({
    required this.auth,
    required this.firestore,
    required this.accounts,
  }) {
    if (auth.app.name != firestore.app.name) {
      throw StateError('Firebase app mismatch.');
    }
  }
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  final RegistrationRepository accounts;

  @override
  String? get ownerId => accounts.readyOwnerId;
  @override
  Stream<String?> get sessionChanges => accounts.sessionChanges;

  String _owner() {
    final owner = ownerId;
    if (owner == null || auth.currentUser?.uid != owner) {
      throw const DefaultModeFailure(
        'Your session changed. Please sign in again.',
      );
    }
    return owner;
  }

  void _check(String owner) {
    if (_owner() != owner) {
      throw const DefaultModeFailure(
        'Your session changed. Please sign in again.',
      );
    }
  }

  @override
  Future<TaskMode?> read() async {
    final owner = _owner();
    try {
      final profile = await OwnerDocumentStore(
        auth: auth,
        firestore: firestore,
      ).read(DocumentCodecs.users, owner).timeout(const Duration(seconds: 20));
      _check(owner);
      if (profile == null) throw StateError('Missing profile');
      return profile.defaultModeSelected ? profile.defaultMode : null;
    } on DefaultModeFailure {
      rethrow;
    } catch (_) {
      throw const DefaultModeFailure(
        'Your default mode could not be loaded. Check your connection and retry.',
      );
    }
  }

  @override
  Future<TaskMode> select(TaskMode mode) async {
    final owner = _owner();
    try {
      final reference = firestore.doc('users/$owner');
      final saved = await firestore.runTransaction<TaskMode>(
        (transaction) async {
          _check(owner);
          final snapshot = await transaction.get(reference);
          _check(owner);
          final profile = DocumentCodecs.users.fromSnapshot(snapshot, null);
          // A retry or concurrent device must not replace an initial choice.
          if (profile.defaultModeSelected) return profile.defaultMode;
          transaction.update(reference, {
            for (final key in ['theme', 'timeZone', 'notificationsEnabled'])
              if (!snapshot.data()!.containsKey(key)) key: profile.fields[key],
            if (profile.fields.containsKey('focusSettings'))
              'focusSettings': profile.fields['focusSettings'],
            'defaultMode': mode.name,
            'defaultModeSelected': true,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return mode;
        },
        timeout: const Duration(seconds: 20),
        maxAttempts: 3,
      );
      _check(owner);
      return saved;
    } on DefaultModeFailure {
      rethrow;
    } catch (_) {
      throw const DefaultModeFailure(
        'Your choice could not be confirmed. Check your connection and retry.',
      );
    }
  }
}
