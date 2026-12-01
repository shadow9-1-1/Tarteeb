import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../planning/data/document_codec.dart';
import '../../planning/data/owner_document_store.dart';
import '../../planning/domain/planning_document.dart';
import '../domain/registration_repository.dart';
import 'account_registration_repository.dart';

class FirebaseRegistrationBackend implements RegistrationBackend {
  FirebaseRegistrationBackend({required this.auth, required this.firestore}) {
    if (auth.app.name != firestore.app.name) {
      throw StateError('Firebase app mismatch.');
    }
  }
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;

  @override
  String? get currentOwnerId => auth.currentUser?.uid;
  @override
  Stream<String?> get authChanges =>
      auth.idTokenChanges().map((user) => user?.uid);

  @override
  Future<String> signIn(String email, String password) async {
    try {
      final result = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return result.user!.uid;
    } on FirebaseAuthException catch (error) {
      throw RegistrationFailure(signInErrorMessage(error.code));
    }
  }

  static String signInErrorMessage(String code) => switch (code) {
    'invalid-credential' ||
    'invalid-login-credentials' ||
    'user-not-found' ||
    'wrong-password' => 'Email or password is incorrect. Please try again.',
    'invalid-email' => 'Enter a valid email address.',
    'user-disabled' => 'This account is disabled. Contact support for help.',
    'network-request-failed' ||
    'timeout' => 'Check your connection and try again.',
    'too-many-requests' => 'Too many attempts. Please wait and try again.',
    'operation-not-allowed' =>
      'Sign-in is currently unavailable. Please try again later.',
    'user-token-expired' ||
    'invalid-user-token' => 'Your session expired. Please sign in again.',
    _ => 'Sign-in could not be completed. Please try again.',
  };

  @override
  Future<bool> restoreIdentity() async {
    final user = auth.currentUser;
    if (user == null) return false;
    try {
      await user.reload().timeout(const Duration(seconds: 20));
      await user.getIdToken(true).timeout(const Duration(seconds: 20));
      return auth.currentUser?.uid == user.uid;
    } on FirebaseAuthException catch (error) {
      if (const [
        'user-disabled',
        'user-not-found',
        'user-token-expired',
        'invalid-user-token',
      ].contains(error.code)) {
        if (auth.currentUser?.uid == user.uid) await auth.signOut();
        return false;
      }
      throw RegistrationFailure(signInErrorMessage(error.code));
    }
  }

  @override
  Future<String> createAccount(String email, String password) async {
    try {
      final result = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      return result.user!.uid;
    } on FirebaseAuthException catch (error) {
      throw RegistrationFailure(switch (error.code) {
        'email-already-in-use' =>
          'This email is already registered. Sign in to your account.',
        'invalid-email' => 'Enter a valid email address.',
        'weak-password' || 'password-does-not-meet-requirements' =>
          'Choose a stronger password that meets the account password policy.',
        'network-request-failed' => 'Check your connection and try again.',
        'too-many-requests' => 'Too many attempts. Please wait and try again.',
        'operation-not-allowed' =>
          'Registration is currently unavailable. Please try again later.',
        _ => 'Your account could not be created. Please try again.',
      });
    }
  }

  OwnerDocumentStore _store(String owner) {
    if (owner != currentOwnerId) {
      throw const RegistrationFailure('Your session changed.');
    }
    return OwnerDocumentStore(auth: auth, firestore: firestore);
  }

  @override
  Future<bool> profileExists(String ownerId) async =>
      await _store(ownerId)
          .read(DocumentCodecs.users, ownerId)
          .timeout(const Duration(seconds: 20)) !=
      null;

  @override
  Future<void> ensureProfile(String ownerId) async {
    final store = _store(ownerId);
    // Server read makes retries idempotent after an uncertain acknowledgement.
    // Never overwrite an existing profile or accept an owner supplied by a form.
    if (await store
            .read(DocumentCodecs.users, ownerId)
            .timeout(const Duration(seconds: 20)) ==
        null) {
      await store.create(
        DocumentCodecs.users,
        UserDocument(
          metadata: store.newMetadata(profile: true),
          displayName: 'Tarteeb user',
          timeZone: 'UTC',
          defaultModeSelected: false,
        ),
      );
    }
  }

  @override
  Future<void> signOut() => auth.signOut();
}
