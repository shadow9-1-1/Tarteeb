import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_loader.dart';
import 'repository_error.dart';

/// Consistent, accessible read states. Refreshes never silently display stale
/// data as a successful result. The caller retains its query and retry scope.
class RepositoryStateView<T> extends StatelessWidget {
  const RepositoryStateView({
    required this.state,
    required this.loadingLabel,
    required this.errorMessage,
    required this.onRetry,
    required this.builder,
    this.retryLabel = 'Retry',
    this.isEmpty,
    this.empty,
    this.sliver = false,
    super.key,
  }) : assert((isEmpty == null) == (empty == null));

  final AsyncValue<T> state;
  final String loadingLabel, errorMessage, retryLabel;
  final VoidCallback onRetry;
  final Widget Function(T) builder;
  final bool Function(T)? isEmpty;
  final Widget? empty;

  /// When true, [builder] must also return a sliver.
  final bool sliver;

  Widget _status(Widget child) => sliver
      ? SliverFillRemaining(hasScrollBody: false, child: Center(child: child))
      : child;

  @override
  Widget build(BuildContext context) => state.when(
    skipLoadingOnRefresh: false,
    skipLoadingOnReload: false,
    skipError: false,
    loading: () => _status(AppLoader(label: loadingLabel)),
    error: (error, _) => _status(
      RepositoryError(
        error: error,
        fallback: errorMessage,
        onRetry: onRetry,
        retryLabel: retryLabel,
      ),
    ),
    data: (value) =>
        isEmpty?.call(value) == true ? _status(empty!) : builder(value),
  );
}
