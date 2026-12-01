import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/registration_repository.dart';

final registrationRepositoryProvider = Provider<RegistrationRepository?>(
  (ref) => null,
);

enum RegistrationStatus { idle, submitting, profilePending, success, failure }

class RegistrationState {
  const RegistrationState({
    this.status = RegistrationStatus.idle,
    this.message,
  });
  final RegistrationStatus status;
  final String? message;
  bool get busy => status == RegistrationStatus.submitting;
}

final registrationViewModelProvider =
    NotifierProvider.autoDispose<RegistrationViewModel, RegistrationState>(
      RegistrationViewModel.new,
    );

class RegistrationViewModel extends Notifier<RegistrationState> {
  @override
  RegistrationState build() => RegistrationState(
    status: ref.watch(registrationRepositoryProvider)?.needsProfile == true
        ? RegistrationStatus.profilePending
        : RegistrationStatus.idle,
  );

  Future<bool> submit({required String email, required String password}) async {
    if (state.busy || state.status == RegistrationStatus.success) return false;
    final repository = ref.read(registrationRepositoryProvider);
    if (repository == null) return false;
    state = const RegistrationState(status: RegistrationStatus.submitting);
    try {
      if (repository.needsProfile) {
        await repository.completeProfile();
      } else {
        await repository.register(email: email, password: password);
      }
      if (!ref.mounted) return false;
      state = const RegistrationState(status: RegistrationStatus.success);
      return true;
    } catch (error) {
      if (!ref.mounted) return false;
      state = RegistrationState(
        status: repository.needsProfile
            ? RegistrationStatus.profilePending
            : RegistrationStatus.failure,
        message: error is RegistrationFailure
            ? error.message
            : 'Registration failed. Please try again.',
      );
      return false;
    }
  }
}
