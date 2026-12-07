import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/data/planning_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('paged server reads retain all records and mode boundaries', (
    tester,
  ) async {
    final config = FirebaseConfig.fromEnvironment(
      AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      ),
    );
    if (config.mode != FirebaseMode.emulator) {
      throw StateError(
        'Paging tests require emulators; live projects are forbidden.',
      );
    }
    final clients = (await initializeFirebase(config))!;
    await clients.auth.signOut();
    await clients.auth.createUserWithEmailAndPassword(
      email: 'paging-${DateTime.now().microsecondsSinceEpoch}@example.test',
      password: 'Emulator-paging-only-123!',
    );
    addTearDown(() async {
      await clients.auth.currentUser?.delete();
      await clients.auth.signOut();
    });
    var active = true;
    final store = OwnerDocumentStore(
      auth: clients.auth,
      firestore: clients.firestore,
      sessionIsCurrent: () => active,
    );
    await store.create(
      DocumentCodecs.users,
      UserDocument(
        metadata: store.newMetadata(profile: true),
        displayName: 'Paging fixture',
        timeZone: 'UTC',
      ),
    );
    final batch = clients.firestore.batch();
    for (var i = 0; i < 253; i++) {
      final task = TaskDocument(
        metadata: DocumentMetadata(
          id: 'row-${i.toString().padLeft(3, '0')}',
          ownerId: store.ownerId,
        ),
        mode: i == 252 ? TaskMode.personal : TaskMode.campus,
        archived: i == 251,
        title: 'Paging fixture',
      );
      batch.set(
        clients.firestore.doc(
          'users/${store.ownerId}/tasks/${task.metadata.id}',
        ),
        {
          ...DocumentCodecs.tasks.toFirestore(task),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
      );
    }
    await batch.commit();
    final tasks = await store.list(DocumentCodecs.tasks, TaskMode.campus);
    expect(tasks.length, 251);
    expect(tasks.map((t) => t.metadata.id).toSet().length, 251);
    expect(tasks.first.metadata.id, 'row-000');
    expect(tasks.last.metadata.id, 'row-250');
    expect(
      (await store.list(DocumentCodecs.tasks, TaskMode.personal)).length,
      1,
    );
    active = false;
    await expectLater(
      store.list(DocumentCodecs.tasks, TaskMode.campus),
      throwsA(
        isA<StoreRejection>().having(
          (error) => error.failure.kind,
          'kind',
          FailureKind.unauthenticated,
        ),
      ),
    );
  });
}
