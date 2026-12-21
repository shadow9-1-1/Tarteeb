import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../planning/domain/planning_document.dart' show validateDocumentId;
import '../../registration/domain/registration_repository.dart';
import '../domain/account_deletion_repository.dart';

Future<bool> hasDeletionRequest(
  FirebaseFirestore firestore,
  String owner,
) async {
  validateDocumentId(owner);
  final snapshot = await firestore
      .doc('accountDeletions/$owner')
      .get(const GetOptions(source: Source.server))
      .timeout(const Duration(seconds: 10));
  return snapshot.exists &&
      !snapshot.metadata.isFromCache &&
      !snapshot.metadata.hasPendingWrites;
}

class FirebaseAccountDeletionRepository implements AccountDeletionRepository {
  FirebaseAccountDeletionRepository({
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
  static const _changed = DeletionFailure(
    'Your session changed. Sign in again.',
  );
  static const _uncertain = DeletionFailure(
    'We could not confirm the request. It may already be queued. Reconnect and retry to check.',
  );

  @override
  Future<void> enqueue({required String password}) async {
    final user = auth.currentUser;
    final owner = accounts.readyOwnerId;
    if (owner == null ||
        user == null ||
        user.uid != owner ||
        user.email == null) {
      throw _changed;
    }
    validateDocumentId(owner);
    var active = true;
    final subscription = accounts.sessionChanges.listen((next) {
      if (next != owner) active = false;
    });
    void check() {
      if (!active ||
          auth.currentUser?.uid != owner ||
          accounts.readyOwnerId != owner) {
        throw _changed;
      }
    }

    try {
      try {
        await user
            .reauthenticateWithCredential(
              EmailAuthProvider.credential(
                email: user.email!,
                password: password,
              ),
            )
            .timeout(const Duration(seconds: 20));
        check();
        await user.getIdToken(true).timeout(const Duration(seconds: 10));
      } on FirebaseAuthException catch (error) {
        throw DeletionFailure(switch (error.code) {
          'invalid-credential' ||
          'wrong-password' ||
          'invalid-login-credentials' =>
            'The password is incorrect. Try again.',
          'too-many-requests' => 'Too many attempts. Try again later.',
          _ => 'We could not verify your password. Sign in again and retry.',
        });
      }
      check();
      final request = firestore.doc('accountDeletions/$owner');
      try {
        await firestore.runTransaction<void>(
          (transaction) async {
            check();
            final current = await transaction.get(request);
            check();
            if (current.exists) return;
            transaction.set(request, {
              'status': 'queued',
              'confirmed': true,
              'requestedAt': FieldValue.serverTimestamp(),
              'attemptAfter': FieldValue.serverTimestamp(),
            });
          },
          timeout: const Duration(seconds: 20),
          maxAttempts: 3,
        );
      } on DeletionFailure {
        rethrow;
      } catch (_) {
        check();
        // A lost acknowledgement must not trigger a second destructive write.
        try {
          if (!await hasDeletionRequest(firestore, owner)) throw _uncertain;
        } catch (_) {
          throw _uncertain;
        }
      }
      check();
    } finally {
      active = false;
      await subscription.cancel();
    }
  }
}
