import 'package:firebase_auth/firebase_auth.dart';

import '../../registration/domain/registration_repository.dart';
import '../domain/password_reset_repository.dart';

class FirebasePasswordResetRepository implements PasswordResetRepository {
  FirebasePasswordResetRepository(FirebaseAuth auth)
    : _send = ((email) => auth.sendPasswordResetEmail(email: email));

  /// Provider-call seam for deterministic error and pending-request tests.
  FirebasePasswordResetRepository.withSender(this._send);
  final Future<void> Function(String email) _send;
  bool _sending = false;

  @override
  Future<void> sendResetEmail(String email) async {
    if (RegistrationValidation.email(email) != null) {
      throw const PasswordResetFailure(PasswordResetFailureKind.invalidAddress);
    }
    if (_sending) {
      throw const PasswordResetFailure(PasswordResetFailureKind.inProgress);
    }
    _sending = true;
    try {
      // No account lookup, custom reset token, or application-owned password flow.
      await _send(email.trim());
    } on FirebaseAuthException catch (error) {
      // Match the neutral success path even when enumeration protection is off.
      if (const [
        'user-not-found',
        'email-not-found',
        'user-disabled',
      ].contains(error.code)) {
        return;
      }
      throw PasswordResetFailure(switch (error.code) {
        'invalid-email' ||
        'missing-email' => PasswordResetFailureKind.invalidAddress,
        'too-many-requests' ||
        'quota-exceeded' => PasswordResetFailureKind.throttled,
        'network-request-failed' ||
        'timeout' => PasswordResetFailureKind.network,
        'operation-not-allowed' => PasswordResetFailureKind.unavailable,
        _ => PasswordResetFailureKind.unknown,
      });
    } catch (_) {
      throw const PasswordResetFailure(PasswordResetFailureKind.unknown);
    } finally {
      _sending = false;
    }
  }
}
