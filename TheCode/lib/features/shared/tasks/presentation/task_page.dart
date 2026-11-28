import 'package:flutter/material.dart';

import '../../../../core/theme/app_tokens.dart';

/// Shared sliver frame for detail and editor screens in either workspace.
class TaskPage extends StatelessWidget {
  const TaskPage({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.page),
          child: child,
        ),
      ),
    ),
  );
}
