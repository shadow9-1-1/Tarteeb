import '../../../../core/domain/failure_messages.dart';

abstract interface class PasswordResetRepository {
  /// Requests the provider workflow without returning whether an account exists.
  Future<void> sendResetEmail(String email);
}

enum PasswordResetFailureKind {
  invalidAddress,
  throttled,
  network,
  unavailable,
  inProgress,
  unknown,
}

class PasswordResetFailure implements Exception {
  const PasswordResetFailure(this.kind);
  final PasswordResetFailureKind kind;

  String get message => switch (kind) {
    PasswordResetFailureKind.invalidAddress => FailureMessages.invalidEmail,
    PasswordResetFailureKind.throttled =>
      'Too many requests. Please wait before trying again.',
    PasswordResetFailureKind.network => 'The request could not be confirmed. Check your connection and inbox before trying again.',
    PasswordResetFailureKind.unavailable =>
      'Password reset is currently unavailable. Please try again later.',
    PasswordResetFailureKind.inProgress =>
      'A reset request is already being sent. Please wait.',
    PasswordResetFailureKind.unknown =>
      'The reset request could not be completed. Please try again.',
  };
}

const passwordResetConfirmation =
    'If an account can be reset using this email, you will receive instructions. Check your inbox and spam folder.';
