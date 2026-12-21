import 'dart:async';

import '../../authentication/domain/sign_in_validation.dart';
import '../../account_deletion/domain/account_deletion_repository.dart';
import '../domain/registration_repository.dart';

/// Shared infrastructure seam for account credentials, sessions and profiles.
abstract interface class RegistrationBackend {
  String? get currentOwnerId;
  Stream<String?> get authChanges;
  Future<String> createAccount(String email, String password);
  Future<String> signIn(String email, String password);
  Future<bool> restoreIdentity();
  Future<bool> profileExists(String ownerId);
  Future<void> ensureProfile(String ownerId);
  Future<void> signOut();
}

/// Coordinates registration and returning-user access through one session gate.
class AccountRegistrationRepository implements RegistrationRepository {
  AccountRegistrationRepository(this._backend) {
    _subscription = _backend.authChanges.listen((owner) {
      if (_readyOwnerId != owner || owner == null) _publish(null);
    }, onError: (Object _) => _publish(null));
  }
  final RegistrationBackend _backend;
  final _changes = StreamController<String?>.broadcast(sync: true);
  late final StreamSubscription<String?> _subscription;
  String? _readyOwnerId;
  Completer<void>? _operation;
  Future<void>? _logout;
  bool _logoutRequired = false;
  bool _disposed = false;
  int _generation = 0;

  @override
  String? get readyOwnerId =>
      !_logoutRequired && _readyOwnerId == _backend.currentOwnerId
      ? _readyOwnerId
      : null;
  @override
  bool get needsProfile =>
      !_logoutRequired &&
      _backend.currentOwnerId != null &&
      readyOwnerId == null;
  @override
  bool get logoutRequired => _logoutRequired;
  @override
  Stream<String?> get sessionChanges => _changes.stream;

  void _publish(String? owner) {
    if (_disposed) return;
    _readyOwnerId = owner;
    _changes.add(owner);
  }

  void _checkOwner(String owner, int generation) {
    if (_disposed ||
        _logoutRequired ||
        generation != _generation ||
        _backend.currentOwnerId != owner) {
      throw const RegistrationFailure(
        'Your session changed. Please sign in again.',
      );
    }
  }

  @override
  Future<void> restoreSession() => _exclusive((generation) async {
    _publish(null);
    final owner = _backend.currentOwnerId;
    if (owner == null || !await _backend.restoreIdentity()) return;
    _checkOwner(owner, generation);
    try {
      final exists = await _backend.profileExists(owner);
      _checkOwner(owner, generation);
      if (exists) _publish(owner);
    } on DeletionPending {
      await _closePendingAccount(owner, generation);
    }
  });

  Future<void> _closePendingAccount(String owner, int generation) async {
    _checkOwner(owner, generation);
    _publish(null);
    try {
      await _backend.signOut();
    } catch (_) {
      _logoutRequired = true;
    }
  }

  @override
  Future<void> register({required String email, required String password}) =>
      _exclusive((generation) async {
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
        _checkOwner(owner, generation);
        await _completeProfile(generation);
      });

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) => _exclusive((generation) async {
    final error =
        RegistrationValidation.email(email) ??
        SignInValidation.password(password);
    if (error != null) throw RegistrationFailure(error);
    _publish(null);
    // A rejected credential attempt must never fall back to another session.
    if (_backend.currentOwnerId != null) await _backend.signOut();
    if (_logoutRequired || generation != _generation) {
      throw const RegistrationFailure('Sign-in was cancelled.');
    }
    final owner = await _backend.signIn(email.trim(), password);
    _checkOwner(owner, generation);
    await _completeProfile(generation, returning: true);
  });

  @override
  Future<void> completeProfile() =>
      _exclusive((generation) => _completeProfile(generation, returning: true));

  Future<void> _completeProfile(
    int generation, {
    bool returning = false,
  }) async {
    final owner = _backend.currentOwnerId;
    if (owner == null) {
      throw const RegistrationFailure(
        'Your session expired. Please sign in again.',
      );
    }
    _checkOwner(owner, generation);
    try {
      await _backend.ensureProfile(owner);
      _checkOwner(owner, generation);
      _publish(owner);
    } on DeletionPending {
      await _closePendingAccount(owner, generation);
      throw const RegistrationFailure(DeletionPending.message);
    } catch (_) {
      _publish(null);
      _checkOwner(owner, generation);
      throw RegistrationFailure(
        returning
            ? 'Your private profile could not be loaded. Retry to continue, or sign out.'
            : 'Your account was created, but your private profile could not be confirmed. Retry setup to continue.',
      );
    }
  }

  Future<void> _exclusive(Future<void> Function(int) action) async {
    if (_operation != null || _disposed || _logoutRequired) {
      throw const RegistrationFailure(
        'Please wait for the current request or finish signing out.',
      );
    }
    final operation = Completer<void>();
    _operation = operation;
    try {
      await action(_generation);
    } finally {
      _operation = null;
      operation.complete();
    }
  }

  @override
  Future<void> signOut() =>
      _logout ??= _signOut().whenComplete(() => _logout = null);

  Future<void> _signOut() async {
    _logoutRequired = true;
    _generation++;
    _publish(
      null,
    ); // Remove protected UI and its state before awaiting the SDK.
    // A late Auth response may still install a token. Clear it after it settles.
    await _operation?.future;
    try {
      await _backend.signOut();
      _logoutRequired = false;
    } catch (_) {
      throw const RegistrationFailure(
        'Sign-out could not finish. Retry sign out to clear this device session.',
      );
    } finally {
      _publish(null);
    }
  }

  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_subscription.cancel());
    unawaited(_changes.close());
  }
}
