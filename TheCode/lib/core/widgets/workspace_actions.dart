import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Equal-width shortcuts with a shared row height even when labels wrap.
/// Rows can grow independently with translation and text scaling.
class WorkspaceActions extends StatelessWidget {
  const WorkspaceActions({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = ButtonStyle(
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      alignment: AlignmentDirectional.centerStart,
      minimumSize: const WidgetStatePropertyAll(Size(48, 52)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      textStyle: WidgetStatePropertyAll(theme.textTheme.bodyMedium),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            constraints.maxWidth *
            14 /
            MediaQuery.textScalerOf(context).scale(14);
        final limit = width >= 1050
            ? 6
            : width >= 940
            ? 5
            : width >= 750
            ? 4
            : width >= 510
            ? 3
            : width >= 268
            ? 2
            : 1;
        final rows = (children.length / limit).ceil();
        final columns = (children.length / rows).ceil();
        return FilledButtonTheme(
          data: FilledButtonThemeData(
            style: style.merge(theme.filledButtonTheme.style),
          ),
          child: OutlinedButtonTheme(
            data: OutlinedButtonThemeData(
              style: style
                  .copyWith(
                    backgroundColor: WidgetStatePropertyAll(
                      colors.surfaceContainerLow,
                    ),
                    foregroundColor: WidgetStatePropertyAll(colors.onSurface),
                    iconColor: WidgetStatePropertyAll(colors.primary),
                    side: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.focused)
                          ? BorderSide(color: colors.primary, width: 2)
                          : BorderSide(color: colors.outlineVariant),
                    ),
                  )
                  .merge(theme.outlinedButtonTheme.style),
            ),
            child: Column(
              children: [
                for (int i = 0; i < children.length; i += columns) ...[
                  if (i > 0) const SizedBox(height: 8),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int j = 0; j < columns; j++) ...[
                          if (j != 0) const SizedBox(width: 8),
                          Expanded(
                            child: i + j < children.length
                                ? children[i + j]
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
