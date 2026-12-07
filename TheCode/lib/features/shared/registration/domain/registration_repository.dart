import '../../../../core/domain/failure_messages.dart';

abstract interface class RegistrationRepository {
  String? get readyOwnerId;
  bool get needsProfile;
  bool get logoutRequired;
  Stream<String?> get sessionChanges;
  Future<void> restoreSession();
  Future<void> register({required String email, required String password});
  Future<void> signIn({required String email, required String password});
  Future<void> completeProfile();
  Future<void> signOut();
}

class RegistrationFailure implements Exception {
  const RegistrationFailure(this.message);
  final String message;
}

abstract final class RegistrationValidation {
  static String? email(String? input) {
    final value = (input ?? '').trim();
    if (value.isEmpty) return 'Enter your email address.';
    final parts = value.split('@');
    if (value.length > 254 ||
        parts.length != 2 ||
        parts.first.length > 64 ||
        !RegExp(r"^[a-zA-Z0-9!#$%&'*+/=?^_`{|}~.-]+$").hasMatch(parts.first) ||
        parts.first.startsWith('.') ||
        parts.first.endsWith('.') ||
        parts.first.contains('..') ||
        !RegExp(
          r'^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$',
        ).hasMatch(parts.last)) {
      return FailureMessages.invalidEmail;
    }
    return null;
  }

  static String? password(String? input) {
    final value = input ?? '';
    if (value.trim().isEmpty) return 'Enter a password.';
    if (value.length < 6) return 'Use at least 6 characters.';
    if (value.length > 4096) return 'Use no more than 4096 characters.';
    return null;
  }
}
