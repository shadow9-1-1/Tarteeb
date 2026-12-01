import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../registration/domain/registration_repository.dart';
import '../domain/password_reset_repository.dart';

final passwordResetRepositoryProvider = Provider<PasswordResetRepository?>(
  (ref) => null,
);

enum PasswordResetStatus {
  idle,
  submitting,
  sent,
  invalidAddress,
  throttled,
  failure,
}

class PasswordResetState {
  const PasswordResetState({
    this.status = PasswordResetStatus.idle,
    this.message,
  });
  final PasswordResetStatus status;
  final String? message;
  bool get busy => status == PasswordResetStatus.submitting;
  String? get emailError =>
      status == PasswordResetStatus.invalidAddress ? message : null;
}

final passwordResetViewModelProvider =
    NotifierProvider.autoDispose<PasswordResetViewModel, PasswordResetState>(
      PasswordResetViewModel.new,
    );

class PasswordResetViewModel extends Notifier<PasswordResetState> {
  @override
  PasswordResetState build() {
    ref.watch(passwordResetRepositoryProvider);
    return const PasswordResetState();
  }

  void edit() {
    if (!state.busy) state = const PasswordResetState();
  }

  Future<void> submit(String email) async {
    if (state.busy || state.status == PasswordResetStatus.sent) return;
    final validation = RegistrationValidation.email(email);
    if (validation != null) {
      state = PasswordResetState(
        status: PasswordResetStatus.invalidAddress,
        message: validation,
      );
      return;
    }
    final repository = ref.read(passwordResetRepositoryProvider);
    if (repository == null) {
      state = PasswordResetState(
        status: PasswordResetStatus.failure,
        message: const PasswordResetFailure(
          PasswordResetFailureKind.unavailable,
        ).message,
      );
      return;
    }
    state = const PasswordResetState(status: PasswordResetStatus.submitting);
    try {
      await repository.sendResetEmail(email);
      if (ref.mounted) {
        state = const PasswordResetState(status: PasswordResetStatus.sent);
      }
    } catch (error) {
      if (!ref.mounted) return;
      final failure = error is PasswordResetFailure
          ? error
          : const PasswordResetFailure(PasswordResetFailureKind.unknown);
      state = PasswordResetState(
        status: switch (failure.kind) {
          PasswordResetFailureKind.invalidAddress =>
            PasswordResetStatus.invalidAddress,
          PasswordResetFailureKind.throttled => PasswordResetStatus.throttled,
          _ => PasswordResetStatus.failure,
        },
        message: failure.message,
      );
    }
  }
}
