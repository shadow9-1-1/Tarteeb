import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../registration/application/registration_view_model.dart';
import '../../registration/domain/registration_repository.dart';

enum SignInStatus { idle, submitting, profilePending, success, failure }

class SignInState {
  const SignInState({this.status = SignInStatus.idle, this.message});
  final SignInStatus status;
  final String? message;
  bool get busy => status == SignInStatus.submitting;
}

final signInViewModelProvider =
    NotifierProvider.autoDispose<SignInViewModel, SignInState>(
      SignInViewModel.new,
    );

class SignInViewModel extends Notifier<SignInState> {
  @override
  SignInState build() => SignInState(
    status: ref.watch(registrationRepositoryProvider)?.needsProfile == true
        ? SignInStatus.profilePending
        : SignInStatus.idle,
  );

  Future<bool> submit({required String email, required String password}) async {
    if (state.busy) return false;
    final repository = ref.read(registrationRepositoryProvider);
    if (repository == null || repository.logoutRequired) return false;
    state = const SignInState(status: SignInStatus.submitting);
    try {
      if (repository.needsProfile) {
        await repository.completeProfile();
      } else {
        await repository.signIn(email: email, password: password);
      }
      if (!ref.mounted) return false;
      state = const SignInState(status: SignInStatus.success);
      return true;
    } catch (error) {
      if (!ref.mounted) return false;
      state = SignInState(
        status: repository.needsProfile
            ? SignInStatus.profilePending
            : SignInStatus.failure,
        message: error is RegistrationFailure
            ? error.message
            : 'Sign-in could not be completed. Please try again.',
      );
      return false;
    }
  }
}
