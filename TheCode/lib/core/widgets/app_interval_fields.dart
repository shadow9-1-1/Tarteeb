import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../domain/field_validation.dart';
import '../theme/app_tokens.dart';
import 'app_text_field.dart';

/// Pairs each date and time when there is room for both inputs.
class AppIntervalFields extends StatelessWidget {
  const AppIntervalFields({
    required this.controllers,
    required this.focusNodes,
    required this.fieldKeys,
    required this.validate,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });
  final Map<IntervalField, TextEditingController> controllers;
  final Map<IntervalField, FocusNode> focusNodes;
  final Map<IntervalField, GlobalKey> fieldKeys;
  final String? Function(IntervalField) validate;
  final VoidCallback onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        context.tr("Time interval (optional)"),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        context.tr(
          "Use device-local dates (YYYY-MM-DD) and 24-hour times (HH:mm). Leave all four fields blank for no interval.",
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      LayoutBuilder(
        builder: (context, constraints) {
          final paired =
              constraints.maxWidth >=
              320 * MediaQuery.textScalerOf(context).scale(17) / 17;
          return Wrap(
            spacing: 12,
            runSpacing: 16,
            children: [
              for (final field in IntervalField.values)
                SizedBox(
                  width: paired
                      ? (constraints.maxWidth - 12) / 2
                      : constraints.maxWidth,
                  child: AppTextField(
                    key: fieldKeys[field],
                    label: switch (field) {
                      IntervalField.startDate => context.tr("Start date"),
                      IntervalField.startTime => context.tr("Start time"),
                      IntervalField.endDate => context.tr("End date"),
                      IntervalField.endTime => context.tr("End time"),
                    },
                    controller: controllers[field],
                    focusNode: focusNodes[field],
                    enabled: enabled,
                    validator: (_) => validate(field),
                    onChanged: (_) => onChanged(),
                    textInputAction: TextInputAction.next,
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}
