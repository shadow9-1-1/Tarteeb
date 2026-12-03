import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/repository_failure.dart';
import '../../registration/application/registration_view_model.dart';

/// A repository belongs to one login, not just a reusable UID. Revocation is
/// immediate at logout, before the SDK completes signing out, and irreversible.
class PlanningSession {
  PlanningSession(this.ownerId);
  final String ownerId;
  bool _active = true;
  bool get active => _active;
  void revoke() => _active = false;
}

final planningSessionProvider = Provider<PlanningSession>((ref) {
  final accounts = ref.watch(registrationRepositoryProvider);
  PlanningSession? session;
  // Subscribe even while signed out so the next confirmed login can recover.
  final subscription = accounts?.sessionChanges.listen((_) {
    session?.revoke();
    ref.invalidateSelf();
  });
  ref.onDispose(() {
    session?.revoke();
    unawaited(subscription?.cancel());
  });
  final owner = accounts?.readyOwnerId;
  if (owner == null) throw const RepositoryFailure(FailureKind.unauthenticated);
  return session = PlanningSession(owner);
}, retry: (count, error) => null);
