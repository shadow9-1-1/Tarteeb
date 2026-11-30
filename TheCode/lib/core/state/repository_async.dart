import 'dart:async';

import 'package:flutter_riverpod/misc.dart';

import '../domain/repository_failure.dart';

RepositoryFailure repositoryFailure(Object error) {
  while (error is ProviderException) {
    error = error.exception;
  }
  return RepositoryFailure.from(error);
}

Future<T> loadRepository<T>(FutureOr<T> Function() load) async {
  try {
    return await load();
  } catch (error) {
    throw repositoryFailure(error);
  }
}

Duration? manualRepositoryRetry(int count, Object error) => null;
