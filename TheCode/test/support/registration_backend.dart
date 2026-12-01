import 'dart:async';

import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';

class MemoryRegistrationBackend implements RegistrationBackend {
  String? owner;
  final changes = StreamController<String?>.broadcast(sync: true);
  final profiles = <String>{};
  final emails = <String>[];
  final passwords = <String>[];
  Object? accountError;
  bool failProfile = false;
  bool commitBeforeFailure = false;
  Completer<void>? profileGate;
  int creates = 0;
  @override
  String? get currentOwnerId => owner;
  @override
  Stream<String?> get authChanges => changes.stream;
  void changeOwner(String? next) {
    owner = next;
    changes.add(next);
  }

  @override
  Future<String> createAccount(String email, String password) async {
    emails.add(email);
    passwords.add(password);
    if (accountError != null) throw accountError!;
    final next = 'owner-${++creates}';
    changeOwner(next);
    return next;
  }

  @override
  Future<bool> profileExists(String ownerId) async =>
      profiles.contains(ownerId);
  @override
  Future<void> ensureProfile(String ownerId) async {
    await profileGate?.future;
    if (ownerId != owner) throw StateError('Session changed');
    if (profiles.contains(ownerId)) return;
    if (commitBeforeFailure) profiles.add(ownerId);
    if (failProfile) throw StateError('Synthetic profile failure');
    profiles.add(ownerId);
  }

  @override
  Future<void> signOut() async => changeOwner(null);
}
