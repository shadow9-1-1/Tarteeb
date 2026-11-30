import 'package:flutter/material.dart';

import '../domain/repository_failure.dart';
import '../state/repository_async.dart';
import 'app_error_banner.dart';

String repositoryReadMessage(Object error, String fallback) =>
    switch (repositoryFailure(error).kind) {
      FailureKind.network =>
        'Cannot reach the service. Check your connection, then retry.',
      FailureKind.timeout =>
        'The service took too long to respond. Please retry.',
      FailureKind.unauthenticated =>
        'Your session has ended. Sign in again to continue.',
      FailureKind.forbidden => 'You do not have access to this information.',
      FailureKind.notFound =>
        'This record is no longer available. Refresh the list.',
      FailureKind.conflict =>
        'This information changed. Reload it before continuing.',
      FailureKind.invalidData =>
        'This information could not be read. Please contact support.',
      FailureKind.unknown => fallback,
    };

String repositoryWriteMessage(Object error, String fallback) {
  final failure = repositoryFailure(error);
  if (failure.writeMayHaveCommitted) {
    return 'The save could not be confirmed. Check the record before trying again. Your draft is still here.';
  }
  return switch (failure.kind) {
    FailureKind.network => 'Cannot reach the service. Your changes are not saved. Reconnect and try again.',
    FailureKind.timeout =>
      'The save timed out. Check the record before trying again.',
    FailureKind.unauthenticated =>
      'Sign in again before saving. Your draft is still here.',
    FailureKind.forbidden =>
      'You do not have permission to save these changes.',
    FailureKind.notFound || FailureKind.conflict =>
      'The record changed or is no longer available. Reload it before saving.',
    FailureKind.invalidData => 'Check your changes before saving again.',
    FailureKind.unknown => fallback,
  };
}

class RepositoryError extends StatelessWidget {
  const RepositoryError({
    required this.error,
    required this.fallback,
    required this.onRetry,
    this.retryLabel = 'Retry',
    super.key,
  });
  final Object error;
  final String fallback;
  final VoidCallback onRetry;
  final String retryLabel;
  @override
  Widget build(BuildContext context) {
    final retry = repositoryFailure(error).canRetryRead;
    return AppErrorBanner(
      message: repositoryReadMessage(error, fallback),
      actionLabel: retry ? retryLabel : null,
      onAction: retry ? onRetry : null,
    );
  }
}
