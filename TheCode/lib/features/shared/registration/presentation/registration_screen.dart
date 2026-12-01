import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../../core/widgets/app_text_field.dart';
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
  bool _showPassword = false;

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
        title: 'Your next chapter starts here',
        subtitle: 'Create your private Tarteeb account.',
        onBack: state.busy ? null : widget.onBack,
        children: [
          if (pending)
            const Text(
              'Your account is ready. Finish saving your private profile to continue.',
            )
          else
            Form(
              key: _form,
              child: AutofillGroup(
                child: Column(
                  children: [
                    AppTextField(
                      label: 'Email',
                      controller: _email,
                      validator: RegistrationValidation.email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                      enableSuggestions: false,
                      enabled: !state.busy,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      label: 'Password',
                      controller: _password,
                      validator: RegistrationValidation.password,
                      helperText: 'Use at least 6 characters.',
                      obscureText: !_showPassword,
                      autofillHints: const [AutofillHints.newPassword],
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      enabled: !state.busy,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: state.busy
                            ? null
                            : () => setState(
                                () => _showPassword = !_showPassword,
                              ),
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        label: Text(
                          _showPassword ? 'Hide password' : 'Show password',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (state.message != null) ...[
            const SizedBox(height: AppSpacing.md),
            AppErrorBanner(message: state.message!),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: pending ? 'Retry setup' : 'Create account',
            isLoading: state.busy,
            loadingLabel: 'Creating your private account',
            onPressed: _submit,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: 'Already have an account? Sign in',
            variant: AppButtonVariant.text,
            onPressed: state.busy ? null : widget.onSignIn,
          ),
        ],
      ),
    );
  }
}
