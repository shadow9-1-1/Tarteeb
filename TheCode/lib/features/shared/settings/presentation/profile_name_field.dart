import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../domain/profile_preferences.dart';

/// Uses the same validation as the persistence patch, including pasted input.
class ProfileNameField extends StatelessWidget {
  const ProfileNameField({
    required this.controller,
    this.enabled = true,
    this.onChanged,
    super.key,
  });
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) => AppTextField(
    label: context.tr("Display name"),
    controller: controller,
    enabled: enabled,
    helperText: context.tr("Your profile name, up to 80 characters."),
    textInputAction: TextInputAction.next,
    onChanged: onChanged,
    validator: ProfilePreferences.displayNameError,
  );
}
