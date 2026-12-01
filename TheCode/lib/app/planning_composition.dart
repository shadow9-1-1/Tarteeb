import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/domain/repository_failure.dart';
import '../core/firebase/firebase_clients.dart';
import '../features/shared/planning/data/firestore_planning_repository.dart';
import '../features/shared/planning/data/owner_document_store.dart';
import '../features/shared/planning/domain/planning_repository.dart';
import '../features/shared/registration/application/registration_view_model.dart';

PlanningRepositories composePlanningRepositories(Ref ref) {
  final clients = ref.watch(firebaseClientsProvider);
  final session = ref.watch(registrationRepositoryProvider)!;
  final subscription = session.sessionChanges.listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(subscription.cancel);
  final owner = session.readyOwnerId;
  if (owner == null || owner != clients.auth.currentUser?.uid) {
    throw const RepositoryFailure(FailureKind.unauthenticated);
  }
  return firestorePlanningRepositories(
    OwnerDocumentStore(auth: clients.auth, firestore: clients.firestore),
  );
}
