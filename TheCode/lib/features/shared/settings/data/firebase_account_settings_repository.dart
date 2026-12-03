import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../planning/data/document_codec.dart';
import '../../planning/data/owner_document_store.dart';
import '../../registration/domain/registration_repository.dart';
import '../domain/app_settings.dart';
import '../domain/profile_preferences.dart';
import '../domain/account_settings_repository.dart';

class FirebaseAccountSettingsRepository implements AccountSettingsRepository {
  FirebaseAccountSettingsRepository({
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
      throw const PreferencesFailure(
        'Your session changed. Please sign in again.',
      );
    }
    return owner;
  }

  void _check(String owner) {
    if (_owner() != owner) {
      throw const PreferencesFailure(
        'Your session changed. Please sign in again.',
      );
    }
  }

  @override
  Future<AppSettings> read() async {
    final owner = _owner();
    try {
      final profile = await OwnerDocumentStore(
        auth: auth,
        firestore: firestore,
      ).read(DocumentCodecs.users, owner).timeout(const Duration(seconds: 20));
      _check(owner);
      if (profile == null) throw StateError('Missing profile');
      return ProfilePreferences.fromFields(profile.fields);
    } catch (_) {
      throw const PreferencesFailure(
        'Your preferences could not be loaded. Check your connection and retry.',
      );
    }
  }

  @override
  Future<AppSettings> update(PreferencesPatch patch) async {
    final owner = _owner();
    final changes = patch.toFields();
    try {
      final reference = firestore.doc('users/$owner');
      final saved = await firestore.runTransaction<AppSettings>(
        (transaction) async {
          _check(owner);
          final snapshot = await transaction.get(reference);
          _check(owner);
          final profile = DocumentCodecs.users.fromSnapshot(snapshot, null);
          final fields = {...profile.fields, ...changes};
          // Fill only missing legacy preferences; patch only explicitly edited fields.
          final repairs = <String, Object?>{
            for (final key in [
              'defaultMode',
              'theme',
              'timeZone',
              'notificationsEnabled',
            ])
              if (!snapshot.data()!.containsKey(key)) key: profile.fields[key],
            if (profile.fields.containsKey('focusSettings'))
              'focusSettings': profile.fields['focusSettings'],
          };
          transaction.update(reference, {
            ...repairs,
            ...changes,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return ProfilePreferences.fromFields(fields);
        },
        timeout: const Duration(seconds: 20),
        maxAttempts: 3,
      );
      _check(owner);
      return saved;
    } catch (_) {
      throw const PreferencesFailure(
        'Your preferences could not be confirmed. Check your connection and retry.',
      );
    }
  }
}
