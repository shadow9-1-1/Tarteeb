import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_error_banner.dart';
import 'onboarding_frame.dart';
import '../../shared/registration/application/registration_view_model.dart';
import '../../shared/registration/presentation/registration_screen.dart';
import '../../shared/authentication/presentation/sign_in_screen.dart';

class AccountEntryScreen extends ConsumerWidget {
  const AccountEntryScreen({
    required this.registration,
    required this.demo,
    required this.onExplore,
    required this.onAlternate,
    required this.onBack,
    this.onSignIn,
    this.onRegistered,
    this.onSignedIn,
    this.onSignOut,
    this.onResetPassword,
    this.busy = false,
    this.errorMessage,
    super.key,
  });
  final bool registration;
  final bool demo;
  final VoidCallback onExplore;
  final VoidCallback onAlternate;
  final VoidCallback onBack;
  final VoidCallback? onSignIn;
  final VoidCallback? onRegistered;
  final Future<void> Function()? onSignedIn;
  final VoidCallback? onSignOut;
  final VoidCallback? onResetPassword;
  final bool busy;
  final String? errorMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(registrationRepositoryProvider);
    if (repository != null && (!registration || repository.logoutRequired)) {
      return SignInScreen(
        onResetPassword: onResetPassword ?? () {},
        onBack: onBack,
        onRegister: onAlternate,
        onSignedIn: onSignedIn ?? () async {},
        onSignOut: onSignOut ?? () {},
        sessionBusy: busy,
        sessionError: errorMessage,
      );
    }
    if (registration && repository != null) {
      return RegistrationScreen(
        onBack: onBack,
        onSignIn: onAlternate,
        onRegistered: onRegistered ?? onExplore,
      );
    }
    return OnboardingFrame(
      title: registration
          ? context.tr("Your next chapter starts here")
          : context.tr("Sign in to Tarteeb"),
      subtitle: registration
          ? context.tr("A place for your campus life and personal goals.")
          : context.tr("A little order. A little more breathing room."),
      onBack: busy ? null : onBack,
      children: [
        IntroductionCard(
          icon: registration ? Icons.person_add_alt : Icons.login,
          title: registration
              ? context.tr("Create an account")
              : demo
              ? context.tr("Try the demo workspace")
              : context.tr("Your account"),
          message: registration
              ? context.tr(
                  "Account creation is not available in this preview. You can explore both spaces without sharing an email or password.",
                )
              : demo
              ? context.tr(
                  "Enter a demo workspace with fictional sample data. No account is created.",
                )
              : onSignIn == null
              ? context.tr(
                  "Account sign-in is not connected in this build. You can still explore the sample dashboards.",
                )
              : context.tr("Continue to sign in to your workspace."),
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: AppSpacing.md),
          AppErrorBanner(message: errorMessage!),
        ],
        const SizedBox(height: AppSpacing.lg),
        if (registration)
          AppButton(label: context.tr("Create account"), onPressed: null)
        else
          AppButton(
            label: demo
                ? context.tr("Enter demo workspace")
                : context.tr("Sign in"),
            loadingLabel: context.tr("Signing in"),
            isLoading: busy,
            onPressed: onSignIn,
          ),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          label: context.tr("Explore the spaces"),
          variant: AppButtonVariant.secondary,
          onPressed: busy ? null : onExplore,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          label: registration
              ? context.tr("Already have an account? Sign in")
              : context.tr("New here? Create account"),
          variant: AppButtonVariant.text,
          onPressed: busy ? null : onAlternate,
        ),
      ],
    );
  }
}
