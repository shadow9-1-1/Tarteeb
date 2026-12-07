import 'package:flutter/foundation.dart';

import '../domain/repository_failure.dart';

/// Only fixed, reviewed values may cross the diagnostic output boundary.
enum DiagnosticEvent {
  startup,
  repositoryRead,
  repositoryWrite,
  signIn,
  registration,
  sessionRestore,
  passwordReset,
  holidays,
  framework,
  unhandledAsync,
}

/// Local debug output only. No analytics, uploads, files or user identifiers.
///
/// There is deliberately no message, context map, exception or stack parameter.
/// Sensitive fields (including unknown future fields) are masked by omission.
abstract final class AppDiagnostics {
  static void record(
    DiagnosticEvent event, {
    FailureKind failure = FailureKind.unknown,
    bool writeMayHaveCommitted = false,
  }) {
    if (!kDebugMode) return;
    debugPrint(
      '[tarteeb] event=${event.name} failure=${failure.name} '
      'writeMayHaveCommitted=$writeMayHaveCommitted',
    );
  }
}
