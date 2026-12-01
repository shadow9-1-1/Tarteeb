import 'dart:async';

import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/registration/domain/registration_repository.dart';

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
  int signIns = 0;
  int signOuts = 0;
  bool validSession = true;
  Object? signInError;
  Object? signOutError;
  Completer<void>? signInGate;
  Completer<void>? signOutGate;
  Completer<void>? restoreGate;
  final accounts = <String, (String, String)>{};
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
    accounts[email] = (next, password);
    changeOwner(next);
    return next;
  }

  @override
  Future<String> signIn(String email, String password) async {
    signIns++;
    emails.add(email);
    passwords.add(password);
    await signInGate?.future;
    if (signInError != null) throw signInError!;
    final account = accounts[email];
    if (account == null || account.$2 != password) {
      throw const RegistrationFailure(
        'Email or password is incorrect. Please try again.',
      );
    }
    changeOwner(account.$1);
    return account.$1;
  }

  @override
  Future<bool> restoreIdentity() async {
    await restoreGate?.future;
    if (!validSession) changeOwner(null);
    return validSession && owner != null;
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
  Future<void> signOut() async {
    signOuts++;
    await signOutGate?.future;
    if (signOutError != null) throw signOutError!;
    changeOwner(null);
  }
}
