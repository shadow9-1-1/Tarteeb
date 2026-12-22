import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../../core/widgets/repository_error.dart';
import '../application/data_export_view_model.dart';

class DataExportSection extends ConsumerWidget {
  const DataExportSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(dataExportRepositoryProvider) == null) {
      return const SizedBox.shrink();
    }
    final state = ref.watch(dataExportViewModelProvider);
    final model = ref.read(dataExportViewModelProvider.notifier);
    final status = state.status;
    final ready = status == ExportStatus.ready;
    final preparing = status == ExportStatus.preparing;
    final saving = status == ExportStatus.saving;
    final message = switch (status) {
      ExportStatus.ready => context.tr(
        "Your file is ready. Choose a private location.",
      ),
      ExportStatus.saved => context.tr("JSON file saved."),
      ExportStatus.downloadRequested => context.tr(
        "Download requested. Check your browser’s downloads.",
      ),
      ExportStatus.cancelled => context.tr("Export cancelled."),
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.lg),
        const Divider(),
        const SizedBox(height: AppSpacing.sm),
        Text(
          context.tr("Your data"),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          context.tr(
            "Export your email, profile, saved Campus and Personal data, archives and reminders on this device. The JSON file is unencrypted. Keep it private.",
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (message != null) Semantics(liveRegion: true, child: Text(message)),
        if (state.failure case final failure?)
          RepositoryError(
            error: failure,
            fallback: context.tr("Could not prepare your export."),
            onRetry: model.prepare,
          )
        else if (status == ExportStatus.saveFailed)
          AppErrorBanner(
            message: context.tr(
              "Could not confirm the save. Check the destination before trying again.",
            ),
            actionLabel: context.tr("Retry"),
            onAction: model.prepare,
          )
        else
          AppButton(
            variant: AppButtonVariant.secondary,
            label: ready
                ? context.tr("Save JSON file")
                : context.tr("Export my data"),
            icon: Icons.download_outlined,
            isLoading: preparing || saving,
            loadingLabel: saving
                ? context.tr("Saving file")
                : context.tr("Preparing export"),
            onPressed: ready ? model.save : model.prepare,
          ),
        if (ready || preparing)
          TextButton(
            onPressed: model.cancel,
            child: Text(context.tr("Cancel export")),
          ),
      ],
    );
  }
}
