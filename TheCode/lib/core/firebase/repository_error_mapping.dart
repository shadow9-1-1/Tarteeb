import 'dart:async';

import 'package:firebase_core/firebase_core.dart';

import '../domain/repository_failure.dart';

RepositoryFailure mapRepositoryError(Object error, {bool writing = false}) {
  if (error is RepositoryFailure) return error;
  final kind = error is FirebaseException
      ? switch (error.code) {
          'unavailable' || 'network-request-failed' => FailureKind.network,
          'deadline-exceeded' => FailureKind.timeout,
          'unauthenticated' ||
          'user-token-expired' => FailureKind.unauthenticated,
          'permission-denied' => FailureKind.forbidden,
          'not-found' => FailureKind.notFound,
          'already-exists' ||
          'aborted' ||
          'failed-precondition' => FailureKind.conflict,
          'invalid-argument' || 'data-loss' => FailureKind.invalidData,
          _ => FailureKind.unknown,
        }
      : RepositoryFailure.from(error).kind;
  return RepositoryFailure(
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
}
