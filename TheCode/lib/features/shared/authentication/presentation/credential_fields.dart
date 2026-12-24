import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_text_field.dart';

/// Shared secure credential inputs for sign-in and registration forms.
class CredentialFields extends StatefulWidget {
  const CredentialFields({
    required this.email,
    required this.password,
    required this.emailValidator,
    required this.passwordValidator,
    required this.onSubmit,
    this.enabled = true,
    this.newPassword = false,
    this.passwordHelper,
    super.key,
  });
  final TextEditingController email;
  final TextEditingController password;
  final FormFieldValidator<String> emailValidator;
  final FormFieldValidator<String> passwordValidator;
  final VoidCallback onSubmit;
  final bool enabled;
  final bool newPassword;
  final String? passwordHelper;

  @override
  State<CredentialFields> createState() => _CredentialFieldsState();
}

class _CredentialFieldsState extends State<CredentialFields> {
  bool _showPassword = false;

  @override
  Widget build(BuildContext context) => AutofillGroup(
    child: Column(
      children: [
        AppTextField(
          label: context.tr("Email"),
          leadingIcon: Icons.mail_outline_rounded,
          controller: widget.email,
          validator: widget.emailValidator,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          autocorrect: false,
          enableSuggestions: false,
          enabled: widget.enabled,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: context.tr("Password"),
          leadingIcon: Icons.lock_outline_rounded,
          controller: widget.password,
          validator: widget.passwordValidator,
          helperText: widget.passwordHelper,
          obscureText: !_showPassword,
          autofillHints: [
            widget.newPassword
                ? AutofillHints.newPassword
                : AutofillHints.password,
          ],
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          enabled: widget.enabled,
          onFieldSubmitted: (_) => widget.onSubmit(),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: widget.enabled
                ? () => setState(() => _showPassword = !_showPassword)
                : null,
            icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
            label: Text(
              _showPassword
                  ? context.tr("Hide password")
                  : context.tr("Show password"),
            ),
          ),
        ),
      ],
    ),
  );
}
