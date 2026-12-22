import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../onboarding/presentation/onboarding_frame.dart';
import '../../account_deletion/presentation/account_deletion.dart';
import '../../registration/application/registration_view_model.dart';
import '../../registration/domain/registration_repository.dart';
import '../application/sign_in_view_model.dart';
import '../domain/sign_in_validation.dart';
import 'credential_fields.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({
    required this.onBack,
    required this.onRegister,
    required this.onSignedIn,
    required this.onSignOut,
    required this.onResetPassword,
    this.sessionBusy = false,
    this.sessionError,
    super.key,
  });
  final VoidCallback onBack;
  final VoidCallback onRegister;
  final Future<void> Function() onSignedIn;
  final VoidCallback onSignOut;
  final VoidCallback onResetPassword;
  final bool sessionBusy;
  final String? sessionError;
  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final repository = ref.read(registrationRepositoryProvider)!;
    if (widget.sessionBusy ||
        repository.logoutRequired ||
        ref.read(signInViewModelProvider).busy) {
      return;
    }
    if (repository.readyOwnerId != null) {
      await widget.onSignedIn();
      return;
    }
    if (!repository.needsProfile &&
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    FocusScope.of(context).unfocus();
    final success = await ref
        .read(signInViewModelProvider.notifier)
        .submit(email: _email.text, password: _password.text);
    if (!mounted) return;
    if (success || repository.needsProfile || repository.logoutRequired) {
      _password.clear();
    }
    if (success) await widget.onSignedIn();
  }

  void _signOut() {
    _password.clear();
    _email.clear();
    ref.invalidate(signInViewModelProvider);
    widget.onSignOut();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(signInViewModelProvider);
    final repository = ref.watch(registrationRepositoryProvider)!;
    final logout = repository.logoutRequired;
    final pending = repository.needsProfile;
    final ready = repository.readyOwnerId != null;
    final busy = state.busy || widget.sessionBusy;
    final message = widget.sessionError ?? state.message;
    return PopScope(
      canPop: !busy,
      child: OnboardingFrame(
        title: context.tr("Sign in to Tarteeb"),
        subtitle: logout
            ? context.tr("Your workspace is locked while sign-out finishes.")
            : context.tr("Welcome back to your private workspace."),
        onBack: busy || logout ? null : widget.onBack,
        children: [
          const AccountDeletionReceipt(),
          if (!logout && !pending && !ready)
            Form(
              key: _form,
              child: CredentialFields(
                email: _email,
                password: _password,
                emailValidator: RegistrationValidation.email,
                passwordValidator: SignInValidation.password,
                enabled: !busy,
                onSubmit: _submit,
              ),
            ),
          if (pending)
            Text(
              context.tr(
                "Your credentials are verified. Load your private profile to continue.",
              ),
            ),
          if (ready)
            Text(context.tr("You are signed in. Continue to your workspace.")),
          if (message != null) ...[
            const SizedBox(height: AppSpacing.md),
            AppErrorBanner(message: message),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: logout
                ? context.tr("Retry sign out")
                : pending
                ? context.tr("Retry profile")
                : ready
                ? context.tr("Open workspace")
                : context.tr("Sign in"),
            loadingLabel: logout
                ? context.tr("Signing out")
                : context.tr("Signing in"),
            isLoading: busy,
            onPressed: logout ? _signOut : _submit,
          ),
          if (!logout && !pending && !ready) ...[
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: context.tr("Forgot password?"),
              variant: AppButtonVariant.text,
              onPressed: busy ? null : widget.onResetPassword,
            ),
          ],
          if (pending) ...[
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: context.tr("Sign out"),
              variant: AppButtonVariant.secondary,
              onPressed: busy ? null : _signOut,
            ),
          ],
          if (!logout) ...[
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: context.tr("New here? Create account"),
              variant: AppButtonVariant.text,
              onPressed: busy ? null : widget.onRegister,
            ),
          ],
        ],
      ),
    );
  }
}
