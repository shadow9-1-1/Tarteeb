import 'package:flutter/material.dart';

import '../../../../core/widgets/app_error_banner.dart';
import '../application/account_settings_view_model.dart';

/// Shared by the workspace and Preferences while displaying local settings.
class SettingsSyncStatus extends StatelessWidget {
  const SettingsSyncStatus({required this.model, super.key});
  final AccountSettingsViewModel model;

  @override
  Widget build(BuildContext context) {
    final state = model.state;
    if (state.status == AccountSettingsStatus.refreshing) {
      return const LinearProgressIndicator(
        semanticsLabel: 'Checking for updated preferences',
      );
    }
    if (state.status == AccountSettingsStatus.refreshFailed) {
      return AppErrorBanner(
        message: 'Using preferences saved on this device. Reconnect and retry to edit them or switch modes.',
        actionLabel: 'Retry',
        onAction: model.restore,
      );
    }
    if (state.cacheWriteFailed) {
      return const AppErrorBanner(
        message: 'Your profile is up to date. This device could not save a copy for quick startup.',
      );
    }
    return const SizedBox.shrink();
  }
}
