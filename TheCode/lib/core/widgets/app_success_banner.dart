import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_tokens.dart';
import '../theme/app_motion.dart';

/// Acknowledged success, kept in the relevant screen instead of a global toast.
class AppSuccessBanner extends StatelessWidget {
  const AppSuccessBanner({required this.message, this.onDismiss, super.key});
  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AppFadeIn(
      trigger: message,
      child: Material(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(AppSpacing.sm),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.check_circle_outline,
                  color: colors.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: TextStyle(color: colors.onSecondaryContainer),
                  ),
                ),
              ),
              if (onDismiss != null)
                IconButton(
                  tooltip: context.tr("Dismiss confirmation"),
                  color: colors.onSecondaryContainer,
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
