import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/widgets/planner_background.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_error_banner.dart';
import '../../core/widgets/app_loader.dart';
import '../../core/widgets/brand_mark.dart';
import 'navigation_controller.dart';

/// The guarded startup state; public introduction pages are separate routes.
class AccessScreen extends StatelessWidget {
  const AccessScreen({required this.navigation, super.key});
  final NavigationController navigation;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: navigation,
    builder: (context, _) => Scaffold(
      body: PlannerBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.page),
              child: navigation.startupFailed
                  ? AppErrorBanner(
                      message: context.tr(
                        "Tarteeb could not start. Please try again.",
                      ),
                      actionLabel: context.tr("Retry"),
                      onAction: navigation.retryStartup,
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BrandMark(size: 96),
                        SizedBox(height: AppSpacing.lg),
                        AppLoader(label: context.tr("Starting Tarteeb")),
                      ],
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}
