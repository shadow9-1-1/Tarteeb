import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../authentication/domain/sign_in_validation.dart';
import '../../registration/application/registration_view_model.dart';
import '../application/account_deletion_view_model.dart';

class AccountDeletionButton extends ConsumerWidget {
  const AccountDeletionButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(accountDeletionRepositoryProvider) == null) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.lg),
        const Divider(),
        const SizedBox(height: AppSpacing.sm),
        Text(
          context.tr("Account deletion"),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          context.tr(
            "Permanently remove your account and all Campus and Personal records.",
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          icon: const Icon(Icons.delete_outline),
          label: Text(context.tr("Delete account")),
          onPressed: () {
            final owner = ref
                .read(registrationRepositoryProvider)
                ?.readyOwnerId;
            if (owner == null) return;
            ref.read(accountDeletionViewModelProvider.notifier).dismiss();
            showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => _DeletionDialog(owner: owner),
            );
          },
        ),
      ],
    );
  }
}

class _DeletionDialog extends ConsumerStatefulWidget {
  const _DeletionDialog({required this.owner});
  final String owner;

  @override
  ConsumerState<_DeletionDialog> createState() => _DeletionDialogState();
}

class _DeletionDialogState extends ConsumerState<_DeletionDialog> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _confirmed = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_confirmed ||
        !_form.currentState!.validate() ||
        ref.read(registrationRepositoryProvider)?.readyOwnerId !=
            widget.owner) {
      return;
    }
    FocusScope.of(context).unfocus();
    final password = _password.text;
    _password.clear();
    await ref
        .read(accountDeletionViewModelProvider.notifier)
        .submit(password: password, confirmed: _confirmed);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(accountDeletionViewModelProvider);
    final locked = state.busy || state.queued;
    return PopScope(
      canPop: !locked,
      child: AlertDialog(
        scrollable: true,
        title: Text(context.tr("Delete your account?")),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr(
                  "You will be signed out. Your profile, tasks, quick notes, courses, habits, goals, projects, routines, calendar and focus history in both modes will be queued for permanent deletion. This includes archived records.",
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: context.tr("Current password"),
                controller: _password,
                enabled: !locked,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                validator: SignInValidation.password,
                keyboardType: TextInputType.visiblePassword,
                autovalidateMode: AutovalidateMode.disabled,
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(context.tr("I understand this cannot be undone.")),
                value: _confirmed,
                onChanged: locked
                    ? null
                    : (value) => setState(() => _confirmed = value == true),
              ),
              if (state.status == DeletionStatus.failed)
                AppErrorBanner(message: state.message!),
              const SizedBox(height: AppSpacing.sm),
              AppButton(
                label: context.tr("Permanently delete account"),
                variant: AppButtonVariant.destructive,
                isLoading: locked,
                loadingLabel: state.queued
                    ? context.tr("Deletion queued")
                    : context.tr("Verifying request"),
                onPressed: _confirmed && !locked ? _submit : null,
              ),
              AppButton(
                label: context.tr("Cancel"),
                variant: AppButtonVariant.text,
                onPressed: locked ? null : () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Visible even after the protected route and its dialog have been removed.
class AccountDeletionReceipt extends ConsumerWidget {
  const AccountDeletionReceipt({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(accountDeletionViewModelProvider);
    if (!state.queued) return const SizedBox.shrink();
    final model = ref.read(accountDeletionViewModelProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            context.tr("Account deletion queued"),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        Text(
          context.tr(
            "Your workspace is locked. Your account and all records in both modes are scheduled for removal.",
          ),
        ),
        if (state.cleaning)
          LinearProgressIndicator(
            semanticsLabel: context.tr("Clearing device data"),
          )
        else if (state.message != null)
          AppErrorBanner(
            message: state.message!,
            actionLabel: context.tr("Retry cleanup"),
            onAction: model.retryCleanup,
          )
        else
          TextButton(
            onPressed: model.dismiss,
            child: Text(context.tr("Dismiss")),
          ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}
