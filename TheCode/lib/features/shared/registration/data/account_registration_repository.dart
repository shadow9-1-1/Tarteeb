import 'dart:async';

import '../domain/registration_repository.dart';

/// Infrastructure seam for testing Auth/profile partial failures and races.
abstract interface class RegistrationBackend {
  String? get currentOwnerId;
  Stream<String?> get authChanges;
  Future<String> createAccount(String email, String password);
  Future<bool> profileExists(String ownerId);
  Future<void> ensureProfile(String ownerId);
  Future<void> signOut();
}

class AccountRegistrationRepository implements RegistrationRepository {
  AccountRegistrationRepository(this._backend) {
    _subscription = _backend.authChanges.listen((owner) {
      if (_readyOwnerId != owner) _publish(null);
    }, onError: (Object _) => _publish(null));
  }
  final RegistrationBackend _backend;
  final _changes = StreamController<String?>.broadcast(sync: true);
  late final StreamSubscription<String?> _subscription;
  String? _readyOwnerId;
  bool _busy = false;
  bool _disposed = false;

  @override
  String? get readyOwnerId =>
      _readyOwnerId == _backend.currentOwnerId ? _readyOwnerId : null;
  @override
  bool get needsProfile =>
      _backend.currentOwnerId != null && readyOwnerId == null;
  @override
  Stream<String?> get sessionChanges => _changes.stream;

  void _publish(String? owner) {
    if (_disposed) return;
    _readyOwnerId = owner;
    _changes.add(owner);
  }

  void _checkOwner(String owner) {
    if (_disposed || _backend.currentOwnerId != owner) {
      throw const RegistrationFailure(
        'Your session changed. Please try again.',
      );
    }
  }

  @override
  Future<void> restoreSession() => _exclusive(() async {
    _publish(null);
    final owner = _backend.currentOwnerId;
    if (owner == null) return;
    final exists = await _backend.profileExists(owner);
    _checkOwner(owner);
    if (exists) _publish(owner);
  });

  @override
  Future<void> register({required String email, required String password}) =>
      _exclusive(() async {
        final error =
            RegistrationValidation.email(email) ??
            RegistrationValidation.password(password);
        if (error != null) throw RegistrationFailure(error);
        if (_backend.currentOwnerId != null) {
          throw const RegistrationFailure(
            'Finish your current account setup first.',
          );
        }
        final owner = await _backend.createAccount(email.trim(), password);
        _checkOwner(owner);
        await _completeProfile();
      });

  @override
  Future<void> completeProfile() => _exclusive(_completeProfile);

  Future<void> _completeProfile() async {
    final owner = _backend.currentOwnerId;
    if (owner == null) {
      throw const RegistrationFailure(
        'Your session expired. Please register again.',
      );
    }
    try {
      await _backend.ensureProfile(owner);
      _checkOwner(owner);
      _publish(owner);
    } catch (_) {
      _publish(null);
      _checkOwner(owner);
      throw const RegistrationFailure(
        'Your account was created, but your private profile could not be confirmed. Retry setup to continue.',
      );
    }
  }

  Future<void> _exclusive(Future<void> Function() action) async {
    if (_busy || _disposed) {
      throw const RegistrationFailure('Please wait for the current request.');
    }
    _busy = true;
    try {
      await action();
    } finally {
      _busy = false;
    }
  }

  @override
  Future<void> signOut() async {
    await _backend.signOut();
    _publish(null);
  }

  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    unawaited(_changes.close());
  }
}
