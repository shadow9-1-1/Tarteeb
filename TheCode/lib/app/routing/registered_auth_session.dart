import 'dart:async';

import '../../features/shared/registration/domain/registration_repository.dart';
import 'auth_session.dart';

/// Auth tokens alone do not unlock the app before profile persistence succeeds.
class RegisteredAuthSession extends AuthSession {
  RegisteredAuthSession(this.repository) {
    _subscription = repository.sessionChanges.listen((_) => notifyListeners());
  }
  final RegistrationRepository repository;
  late final StreamSubscription<String?> _subscription;
  @override
  bool get isAuthenticated => repository.readyOwnerId != null;
  @override
  bool get canSignIn => false; // Returning-user sign-in belongs to FR-S02.
  @override
  Future<void> restore() => repository.restoreSession();
  @override
  Future<void> signIn() async => throw StateError('Use account registration.');
  @override
  Future<void> signOut() => repository.signOut();
  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
