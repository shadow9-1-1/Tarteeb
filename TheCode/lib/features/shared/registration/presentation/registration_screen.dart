import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../authentication/presentation/credential_fields.dart';
import '../../../onboarding/presentation/onboarding_frame.dart';
import '../application/registration_view_model.dart';
import '../domain/registration_repository.dart';

class RegistrationScreen extends ConsumerStatefulWidget {
  const RegistrationScreen({
    required this.onBack,
    required this.onSignIn,
    required this.onRegistered,
    super.key,
  });
  final VoidCallback onBack;
  final VoidCallback onSignIn;
  final VoidCallback onRegistered;
  @override
  ConsumerState<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends ConsumerState<RegistrationScreen> {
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
    final state = ref.read(registrationViewModelProvider);
    if (state.busy) return;
    final pending = ref.read(registrationRepositoryProvider)!.needsProfile;
    if (!pending && !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final completed = await ref
        .read(registrationViewModelProvider.notifier)
        .submit(email: _email.text, password: _password.text);
    if (!mounted) return;
    if (completed || ref.read(registrationRepositoryProvider)!.needsProfile) {
      _password.clear();
    }
    if (completed) widget.onRegistered();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(registrationViewModelProvider);
    final pending = ref.watch(registrationRepositoryProvider)!.needsProfile;
    return PopScope(
      canPop: !state.busy,
      child: OnboardingFrame(
        title: context.tr("Your next chapter starts here"),
        subtitle: context.tr("Create your private Tarteeb account."),
        onBack: state.busy ? null : widget.onBack,
        children: [
          if (pending)
            Text(
              context.tr(
                "Your account is ready. Finish saving your private profile to continue.",
              ),
            )
          else
            Form(
              key: _form,
              child: CredentialFields(
                email: _email,
                password: _password,
                emailValidator: RegistrationValidation.email,
                passwordValidator: RegistrationValidation.password,
                newPassword: true,
                passwordHelper: context.tr("Use at least 6 characters."),
                enabled: !state.busy,
                onSubmit: _submit,
              ),
            ),
          if (state.message != null) ...[
            const SizedBox(height: AppSpacing.md),
            AppErrorBanner(message: state.message!),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: pending
                ? context.tr("Retry setup")
                : context.tr("Create account"),
            isLoading: state.busy,
            loadingLabel: context.tr("Creating your private account"),
            onPressed: _submit,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: context.tr("Already have an account? Sign in"),
            variant: AppButtonVariant.text,
            onPressed: state.busy ? null : widget.onSignIn,
          ),
        ],
      ),
    );
  }
}
