import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import 'onboarding_frame.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({
    required this.onContinue,
    required this.onBack,
    super.key,
  });
  final VoidCallback onContinue;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => OnboardingFrame(
    title: context.tr("Your plans. Your choice."),
    subtitle: context.tr("A little clarity before you begin."),
    step: 1,
    onBack: onBack,
    children: [
      IntroductionCard(
        icon: Icons.shield_outlined,
        title: context.tr("Know what stays on this device"),
        message: context.tr(
          "We save your setup progress and preferred space on this device. The previews contain fictional plans. Exploring them does not create an account or upload your plans.",
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      IntroductionCard(
        icon: Icons.notifications_none_rounded,
        title: context.tr("Reminders can wait"),
        message: context.tr(
          "Notifications are not enabled in this preview, and we will not ask for permission now. When you save a reminder, you can decide whether to allow device notifications.",
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      AppButton(
        label: context.tr("Choose your space"),
        icon: Icons.arrow_forward,
        onPressed: onContinue,
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        context.tr("Continue without enabling notifications."),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ],
  );
}
