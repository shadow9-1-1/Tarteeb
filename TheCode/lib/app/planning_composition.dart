import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/domain/repository_failure.dart';
import '../core/firebase/firebase_clients.dart';
import '../features/shared/planning/data/firestore_planning_repository.dart';
import '../features/shared/planning/data/owner_document_store.dart';
import '../features/shared/planning/domain/planning_repository.dart';

final _ownerProvider = StreamProvider<String?>(
  (ref) => ref
      .watch(firebaseClientsProvider)
      .auth
      .authStateChanges()
      .map((user) => user?.uid),
  retry: (count, error) => null,
);

PlanningRepositories composePlanningRepositories(Ref ref) {
  final clients = ref.watch(firebaseClientsProvider);
  final owner = ref.watch(_ownerProvider).asData?.value;
  if (owner == null || owner != clients.auth.currentUser?.uid) {
    throw const RepositoryFailure(FailureKind.unauthenticated);
  }
  return firestorePlanningRepositories(
    OwnerDocumentStore(auth: clients.auth, firestore: clients.firestore),
  );
}
