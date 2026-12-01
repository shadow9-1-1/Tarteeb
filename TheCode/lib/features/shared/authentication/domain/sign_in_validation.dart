abstract final class SignInValidation {
  // Existing credentials must not be rejected by a newer registration policy.
  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Enter your password.';
    if (value.length > 4096) return 'Use no more than 4096 characters.';
    return null;
  }
}
