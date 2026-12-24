import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../onboarding/presentation/onboarding_frame.dart';
import '../../registration/domain/registration_repository.dart';
import '../application/password_reset_view_model.dart';
import '../domain/password_reset_repository.dart';

class PasswordResetScreen extends ConsumerStatefulWidget {
  const PasswordResetScreen({required this.onSignIn, super.key});
  final VoidCallback onSignIn;
  @override
  ConsumerState<PasswordResetScreen> createState() =>
      _PasswordResetScreenState();
}

class _PasswordResetScreenState extends ConsumerState<PasswordResetScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(passwordResetViewModelProvider).busy ||
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    FocusScope.of(context).unfocus();
    await ref.read(passwordResetViewModelProvider.notifier).submit(_email.text);
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(passwordResetRepositoryProvider) != null;
    final state = ref.watch(passwordResetViewModelProvider);
    final sent = state.status == PasswordResetStatus.sent;
    return PopScope(
      canPop: !state.busy,
      child: OnboardingFrame(
        title: sent
            ? context.tr("Check your email")
            : context.tr("Reset your password"),
        subtitle: sent
            ? context.tr("Follow the instructions to choose a new password.")
            : context.tr(
                "Enter your email to request password reset instructions.",
              ),
        onBack: state.busy ? null : widget.onSignIn,
        children: [
          if (!available)
            Text(context.tr("Password reset is unavailable in this preview."))
          else if (sent)
            Semantics(
              liveRegion: true,
              child: Text(context.tr(passwordResetConfirmation)),
            )
          else ...[
            Form(
              key: _form,
              child: AutofillGroup(
                child: AppTextField(
                  label: context.tr("Email"),
                  leadingIcon: Icons.mail_outline_rounded,
                  controller: _email,
                  validator: RegistrationValidation.email,
                  errorText: state.emailError,
                  enabled: !state.busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.email],
                  onChanged: (_) =>
                      ref.read(passwordResetViewModelProvider.notifier).edit(),
                  onFieldSubmitted: (_) => _submit(),
                ),
              ),
            ),
            if (state.message != null && state.emailError == null) ...[
              const SizedBox(height: AppSpacing.md),
              AppErrorBanner(message: state.message!),
            ],
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label:
                  state.status == PasswordResetStatus.throttled ||
                      state.status == PasswordResetStatus.failure
                  ? context.tr("Try again")
                  : context.tr("Send reset email"),
              isLoading: state.busy,
              loadingLabel: context.tr("Sending request"),
              onPressed: _submit,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: context.tr("Back to sign in"),
            variant: sent ? AppButtonVariant.primary : AppButtonVariant.text,
            onPressed: state.busy ? null : widget.onSignIn,
          ),
          if (sent) ...[
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: context.tr("Use another email"),
              variant: AppButtonVariant.text,
              onPressed: () {
                _email.clear();
                ref.read(passwordResetViewModelProvider.notifier).edit();
              },
            ),
          ],
        ],
      ),
    );
  }
}
