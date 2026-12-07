import 'dart:async';

import 'package:firebase_core/firebase_core.dart';

import '../domain/repository_failure.dart';
import '../diagnostics/app_diagnostics.dart';

RepositoryFailure mapRepositoryError(Object error, {bool writing = false}) {
  if (error is RepositoryFailure) {
    _record(error, writing);
    return error;
  }
  final kind = classifyServiceFailure(error);
  final failure = RepositoryFailure(
    kind,
    writeMayHaveCommitted:
        writing &&
        (error is FirebaseException || error is TimeoutException) &&
        {
          FailureKind.network,
          FailureKind.timeout,
          FailureKind.unknown,
        }.contains(kind),
  );
  _record(failure, writing);
  return failure;
}

/// Examines only known codes/types; never stringifies an SDK error.
FailureKind classifyServiceFailure(Object error) => error is FirebaseException
    ? switch (error.code) {
        'unavailable' || 'network-request-failed' => FailureKind.network,
        'deadline-exceeded' || 'timeout' => FailureKind.timeout,
        'unauthenticated' ||
        'user-token-expired' ||
        'invalid-user-token' => FailureKind.unauthenticated,
        'permission-denied' => FailureKind.forbidden,
        'not-found' => FailureKind.notFound,
        'already-exists' ||
        'aborted' ||
        'failed-precondition' => FailureKind.conflict,
        'invalid-argument' || 'data-loss' => FailureKind.invalidData,
        _ => FailureKind.unknown,
      }
    : RepositoryFailure.from(error).kind;

void _record(RepositoryFailure failure, bool writing) => AppDiagnostics.record(
  writing ? DiagnosticEvent.repositoryWrite : DiagnosticEvent.repositoryRead,
  failure: failure.kind,
  writeMayHaveCommitted: failure.writeMayHaveCommitted,
);
