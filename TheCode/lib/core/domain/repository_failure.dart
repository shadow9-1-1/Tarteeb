import 'dart:async';

enum FailureKind {
  network,
  timeout,
  unauthenticated,
  forbidden,
  notFound,
  conflict,
  invalidData,
  unknown,
}

/// Safe classification only; backend messages, paths and credentials stay out.
class RepositoryFailure implements Exception {
  const RepositoryFailure(this.kind, {this.writeMayHaveCommitted = false});
  final FailureKind kind;
  final bool writeMayHaveCommitted;
  bool get canRetryRead => switch (kind) {
    FailureKind.network || FailureKind.timeout || FailureKind.unknown => true,
    _ => false,
  };
  static RepositoryFailure from(Object error) => switch (error) {
    RepositoryFailure failure => failure,
    TimeoutException() => const RepositoryFailure(FailureKind.timeout),
    FormatException() ||
    ArgumentError() => const RepositoryFailure(FailureKind.invalidData),
    _ => const RepositoryFailure(FailureKind.unknown),
  };
  @override
  String toString() => 'RepositoryFailure(${kind.name})';
}
