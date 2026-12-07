/// Reviewed copy only: never append exception messages or user input.
abstract final class FailureMessages {
  static const invalidEmail = 'Enter a valid email address.';
  static const network = 'Check your connection and try again.';
  static const throttled = 'Too many attempts. Please wait and try again.';
  static const sessionExpired = 'Your session expired. Please sign in again.';
}
