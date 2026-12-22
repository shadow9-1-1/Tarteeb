import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/default_mode_view_model.dart';
import 'onboarding_frame.dart';

class DefaultModeScreen extends StatelessWidget {
  const DefaultModeScreen({
    required this.model,
    required this.onSignOut,
    super.key,
  });
  final DefaultModeViewModel model;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => StreamBuilder<DefaultModeState>(
    stream: model.changes,
    initialData: model.state,
    builder: (context, _) {
      final state = model.state;
      return PopScope(
        canPop: false,
        child: OnboardingFrame(
          title: context.tr("Choose your default mode"),
          subtitle: context.tr(
            "Your account will open in this space. You can switch spaces while planning.",
          ),
          children: [
            if (state.status == DefaultModeStatus.loading)
              Center(
                child: CircularProgressIndicator(
                  semanticsLabel: context.tr("Loading your default mode"),
                ),
              )
            else if (state.status != DefaultModeStatus.loadFailed) ...[
              for (final mode in TaskMode.values) ...[
                ModeChoiceTile(
                  mode: mode,
                  selected: state.selected == mode,
                  onTap: state.busy ? null : () => model.choose(mode),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
            ],
            if (state.message != null) ...[
              AppErrorBanner(message: state.message!),
              const SizedBox(height: AppSpacing.md),
            ],
            if (state.status == DefaultModeStatus.loadFailed)
              AppButton(
                label: context.tr("Retry loading"),
                onPressed: model.load,
              )
            else if (state.status != DefaultModeStatus.loading)
              AppButton(
                label: context.tr("Save default mode"),
                loadingLabel: context.tr("Saving your choice"),
                isLoading: state.status == DefaultModeStatus.saving,
                onPressed: model.save,
              ),
            const SizedBox(height: AppSpacing.md),
            AppButton(
              label: context.tr("Sign out"),
              variant: AppButtonVariant.text,
              onPressed: onSignOut,
            ),
          ],
        ),
      );
    },
  );
}

/// Mutually exclusive choice with explicit checked-state accessibility.
class ModeChoiceTile extends StatelessWidget {
  const ModeChoiceTile({
    required this.mode,
    required this.selected,
    this.onTap,
    super.key,
  });
  final TaskMode mode;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = mode == TaskMode.campus
        ? context.tr("Campus")
        : context.tr("Personal");
    return Semantics(
      label: label,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      enabled: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: Card(
        color: selected ? Theme.of(context).colorScheme.primaryContainer : null,
        child: ListTile(
          contentPadding: const EdgeInsets.all(AppSpacing.md),
          leading: Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_off,
          ),
          title: Text(label),
          subtitle: Text(
            mode == TaskMode.campus
                ? context.tr("Classes, study and coursework")
                : context.tr("Routines, goals and everyday plans"),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
