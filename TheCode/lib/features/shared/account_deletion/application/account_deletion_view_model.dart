import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../authentication/domain/sign_in_validation.dart';
import '../../focus/application/focus_timer_view_model.dart';
import '../../registration/application/registration_view_model.dart';
import '../../reminders/application/reminder_controller.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../../settings/application/language_view_model.dart';
import '../domain/account_deletion_repository.dart';

final accountDeletionRepositoryProvider = Provider<AccountDeletionRepository?>(
  (ref) => null,
);

final accountDeletionViewModelProvider =
    NotifierProvider<AccountDeletionViewModel, AccountDeletionState>(
      AccountDeletionViewModel.new,
    );

enum DeletionStatus { idle, submitting, failed, queued }

class AccountDeletionState {
  const AccountDeletionState({
    this.status = DeletionStatus.idle,
    this.message,
    this.cleaning = false,
  });
  final DeletionStatus status;
  final String? message;
  final bool cleaning;
  bool get queued => status == DeletionStatus.queued;
  bool get busy => status == DeletionStatus.submitting || cleaning;
}

class AccountDeletionViewModel extends Notifier<AccountDeletionState> {
  int _generation = 0;
  String? _cleanupOwner;

  @override
  AccountDeletionState build() {
    final accounts = ref.watch(registrationRepositoryProvider);
    var previous = accounts?.readyOwnerId;
    final subscription = accounts?.sessionChanges.listen((owner) {
      if (owner == previous) return;
      previous = owner;
      if (owner == null && state.queued) return;
      _generation++;
      _cleanupOwner = null;
      state = const AccountDeletionState();
    });
    ref.onDispose(() {
      _generation++;
      subscription?.cancel();
    });
    return const AccountDeletionState();
  }

  void dismiss() {
    if (state.busy) return;
    _cleanupOwner = null;
    state = const AccountDeletionState();
  }

  Future<void> submit({
    required String password,
    required bool confirmed,
  }) async {
    if (state.busy || state.queued) return;
    final accounts = ref.read(registrationRepositoryProvider);
    final repository = ref.read(accountDeletionRepositoryProvider);
    final owner = accounts?.readyOwnerId;
    final error = !confirmed
        ? 'Confirm that you understand deletion is permanent.'
        : SignInValidation.password(password);
    if (error != null ||
        owner == null ||
        repository == null ||
        accounts == null) {
      state = AccountDeletionState(
        status: DeletionStatus.failed,
        message: error ?? 'Sign in again to delete your account.',
      );
      return;
    }
    final generation = _generation;
    state = const AccountDeletionState(status: DeletionStatus.submitting);
    try {
      await repository.enqueue(password: password);
    } catch (error) {
      if (ref.mounted && generation == _generation) {
        state = AccountDeletionState(
          status: DeletionStatus.failed,
          message: error is DeletionFailure ? error.message : 'Unable to verify the request. Check your connection and retry.',
        );
      }
      return;
    }
    if (!ref.mounted ||
        generation != _generation ||
        accounts.readyOwnerId != owner) {
      return;
    }
    // Keep the receipt through sign-out, never into the next signed-in session.
    _cleanupOwner = owner;
    state = const AccountDeletionState(
      status: DeletionStatus.queued,
      cleaning: true,
    );
    try {
      await accounts.signOut();
    } catch (_) {
      // Registration locks the workspace and exposes Retry sign out.
    }
    if (ref.mounted && generation == _generation) await _clearDevice(owner);
  }

  Future<void> retryCleanup() async {
    final owner = _cleanupOwner;
    if (state.busy || !state.queued || owner == null) return;
    state = const AccountDeletionState(
      status: DeletionStatus.queued,
      cleaning: true,
    );
    await _clearDevice(owner);
  }

  Future<void> _clearDevice(String owner) async {
    final generation = _generation;
    String? warning;
    try {
      final cache = ref.read(accountSettingsCacheProvider);
      final language = ref.read(languageRepositoryProvider);
      final timer = ref.read(focusTimerViewModelProvider);
      final reminders = ref.read(reminderControllerProvider);
      await Future.wait([
        if (cache != null) cache.clear(owner),
        if (language != null) language.clear(owner),
        if (timer != null) timer.forgetOwner(owner),
        if (reminders != null) reminders.forgetOwner(owner),
      ]).timeout(const Duration(seconds: 15));
    } catch (_) {
      warning = 'Some local data or alarms could not be cleared. Retry device cleanup.';
    }
    if (!ref.mounted || generation != _generation) return;
    if (warning == null) _cleanupOwner = null;
    state = AccountDeletionState(
      status: DeletionStatus.queued,
      message: warning,
    );
  }
}
