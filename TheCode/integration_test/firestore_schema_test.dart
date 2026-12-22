import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/core/firebase/firebase_clients.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/data/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../test/support/planning_documents.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late FirebaseClients clients;
  late String emulatorHost;
  late OwnerDocumentStore store;
  late String alice, bob, emailA, emailB;
  late List<PlanningDocument> records;
  final createdEmails = <String>[];
  var initialized = false;
  // Synthetic credentials are restricted to the demo Auth emulator below.
  const password = 'Emulator-fixture-only-123!';

  DocumentCodec<PlanningDocument> codec(PlanningDocument record) =>
      DocumentCodecs.all.singleWhere((c) => c.kind == record.kind);
  DocumentReference<Map<String, dynamic>> ref(
    PlanningDocument record, {
    String? uid,
  }) => clients.firestore.doc(
    record.kind == DocumentKind.user
        ? 'users/${uid ?? alice}'
        : 'users/${uid ?? alice}/${record.kind.collection}/${record.metadata.id}',
  );
  Map<String, dynamic> writeData(
    PlanningDocument record, {
    bool create = false,
  }) => {
    ...codec(record).toFirestore(record),
    if (create) 'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  };
  Future<void> denied(Future<dynamic> operation) => expectLater(
    operation.timeout(const Duration(seconds: 20)),
    throwsA(
      isA<FirebaseException>().having(
        (e) => e.code,
        'code',
        'permission-denied',
      ),
    ),
  );

  setUpAll(() async {
    final config = FirebaseConfig.fromEnvironment(
      AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      ),
    );
    if (config.mode != FirebaseMode.emulator) {
      throw StateError(
        'This test requires config/emulator.json; live projects are forbidden.',
      );
    }
    emulatorHost = config.host;
    clients = (await initializeFirebase(config))!;
    initialized = true;
    final suffix = DateTime.now().microsecondsSinceEpoch;
    emailA = 'schema-a-$suffix@example.test';
    emailB = 'schema-b-$suffix@example.test';
    alice = (await clients.auth.createUserWithEmailAndPassword(
      email: emailA,
      password: password,
    )).user!.uid;
    createdEmails.add(emailA);
    store = OwnerDocumentStore(
      auth: clients.auth,
      firestore: clients.firestore,
    );
    records = sampleDocuments(alice, resolved: false);
    // Both owners have populated collections, so denied reads are meaningful.
    for (final record in records) {
      await store.create(codec(record), record);
    }
    bob = (await clients.auth.createUserWithEmailAndPassword(
      email: emailB,
      password: password,
    )).user!.uid;
    createdEmails.add(emailB);
    final bobStore = OwnerDocumentStore(
      auth: clients.auth,
      firestore: clients.firestore,
    );
    for (final record in sampleDocuments(bob, resolved: false)) {
      await bobStore.create(codec(record), record);
    }
    await bobStore.create(
      DocumentCodecs.courses,
      CourseDocument(
        metadata: DocumentMetadata(id: 'bob-only-course', ownerId: bob),
        code: 'B',
        title: 'Other owner course',
        term: '2026',
      ),
    );
  });

  setUp(() async {
    await clients.auth.signInWithEmailAndPassword(
      email: emailA,
      password: password,
    );
    store = OwnerDocumentStore(
      auth: clients.auth,
      firestore: clients.firestore,
    );
  });

  tearDownAll(() async {
    if (!initialized) {
      return;
    }
    for (final email in createdEmails) {
      final credential = await clients.auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      await credential.user!.delete();
    }
    await clients.auth.signOut();
    await clients.firestore.terminate();
    await clients.app.delete();
  });

  testWidgets(
    'repositories reject unavailable reads/writes and acknowledge server commits',
    (tester) async {
      final repository = firestorePlanningRepositories(store).tasks;
      final draft = TaskDocument(
        metadata: repository.newMetadata(),
        mode: TaskMode.campus,
        title: 'Acknowledgement fixture',
      );
      // A populated native cache must not hide an unavailable server read.
      expect(await repository.list(TaskMode.campus), isNotEmpty);
      await clients.firestore.disableNetwork();
      try {
        await expectLater(
          repository.list(TaskMode.campus),
          throwsA(isA<RepositoryFailure>()),
        );
      } finally {
        await clients.firestore.enableNetwork();
      }

      // This SDK's disableNetwork() does not stop transaction RPCs. Use an
      // unreachable local endpoint to test a genuinely unavailable write server.
      // Auth still uses the demo emulator; no live credentials or services.
      final unreachableApp = await Firebase.initializeApp(
        name: 'unreachable-repository',
        options: clients.app.options,
      );
      final unreachableAuth = FirebaseAuth.instanceFor(app: unreachableApp);
      final unreachableFirestore = FirebaseFirestore.instanceFor(
        app: unreachableApp,
      );
      try {
        await unreachableAuth.useAuthEmulator(emulatorHost, 9099);
        await unreachableAuth.signInWithEmailAndPassword(
          email: emailA,
          password: password,
        );
        unreachableFirestore.settings = const Settings(
          persistenceEnabled: false,
        );
        unreachableFirestore.useFirestoreEmulator(emulatorHost, 65530);
        final unavailable = firestorePlanningRepositories(
          OwnerDocumentStore(
            auth: unreachableAuth,
            firestore: unreachableFirestore,
          ),
        ).tasks;
        await expectLater(
          unavailable.create(draft),
          throwsA(isA<RepositoryFailure>()),
        );
      } finally {
        await unreachableFirestore.terminate();
        await unreachableAuth.signOut();
        await unreachableApp.delete();
      }
      expect(
        await repository.fetch(draft.metadata.id, TaskMode.campus),
        isNull,
      );
      final receipt = await repository.create(draft);
      expect(receipt.documentId, draft.metadata.id);
      final saved = (await repository.fetch(
        receipt.documentId,
        TaskMode.campus,
      ))!;
      expect(saved.metadata.hasPendingTimestamps, isFalse);
      await expectLater(
        repository.create(draft),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.conflict,
          ),
        ),
      );
      await repository.update(
        PlanningDocument.fromFields(saved.metadata, saved.kind, {
          ...saved.fields,
          'archived': true,
        }) as TaskDocument,
      );
    },
  );

  testWidgets('timezone allowlist stays within the rule evaluation budget', (
    tester,
  ) async {
    final meeting = records.firstWhere(
      (record) => record.kind == DocumentKind.meeting,
    );
    for (final zone in [
      'America/Argentina/Buenos_Aires',
      'Asia/Tokyo',
      'UTC',
      'US/Eastern',
    ]) {
      await ref(
        meeting,
      ).update({'timeZone': zone, 'updatedAt': FieldValue.serverTimestamp()});
      expect(
        (await store.read(
          DocumentCodecs.meetings,
          meeting.metadata.id,
        ))!.timeZone,
        zone,
      );
    }
    await ref(meeting).update({
      'timeZone': 'Africa/Cairo',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  });

  testWidgets(
    'owner creates, reads and updates every schema with server audit times',
    (tester) async {
      for (final original in records) {
        final c = codec(original);
        final saved = (await store.read(c, original.metadata.id))!;
        expect(saved.metadata.ownerId, alice);
        expect(saved.metadata.createdAt, isNotNull);
        expect(
          saved.metadata.updatedAt!.isBefore(saved.metadata.createdAt!),
          isFalse,
        );
        expect(saved.fields, {
          ...original.fields,
          if (original.kind == DocumentKind.task)
            'completedAt': original.fields['status'] == 'completed'
                ? saved.metadata.createdAt
                : null,
        });
        final changed = PlanningDocument.fromFields(
          saved.metadata,
          saved.kind,
          {
            ...saved.fields,
            if (saved.kind == DocumentKind.user)
              'displayName': 'Updated fixture',
            if (saved.fields.containsKey('title')) 'title': 'Updated fixture',
            if (saved.kind == DocumentKind.focus) 'durationSeconds': 1000,
          },
        );
        await store.update(c, changed);
        final updated = (await store.read(c, original.metadata.id))!;
        expect(updated.fields, changed.fields);
        expect(updated.metadata.createdAt, saved.metadata.createdAt);
        expect(
          updated.metadata.updatedAt!.isBefore(saved.metadata.updatedAt!),
          isFalse,
        );
        await expectLater(store.create(c, original), throwsStateError);
      }
    },
  );

  testWidgets(
    'all collections reject cross-owner reads, creates, updates and deletes',
    (tester) async {
      for (final record in records) {
        final foreign = ref(record, uid: bob);
        await denied(foreign.get(const GetOptions(source: Source.server)));
        await denied(
          foreign.set({...writeData(record, create: true), 'ownerId': bob}),
        );
        // Exercise the create rule too, not only overwrites of Bob's fixtures.
        final freshOwner = record.kind == DocumentKind.user
            ? 'foreign-new-owner'
            : bob;
        final freshPath = record.kind == DocumentKind.user
            ? 'users/$freshOwner'
            : 'users/$freshOwner/${record.kind.collection}/forbidden-new';
        await denied(
          clients.firestore.doc(freshPath).set({
            ...writeData(record, create: true),
            'ownerId': freshOwner,
          }),
        );
        await denied(
          foreign.update({'updatedAt': FieldValue.serverTimestamp()}),
        );
        await denied(foreign.delete());
        await denied(
          ref(
            record,
          ).update({'ownerId': bob, 'updatedAt': FieldValue.serverTimestamp()}),
        );
        final spoofed = PlanningDocument.fromFields(
          DocumentMetadata(
            id: record.kind == DocumentKind.user ? bob : record.metadata.id,
            ownerId: bob,
          ),
          record.kind,
          record.fields,
        );
        await expectLater(
          store.create(codec(record), spoofed),
          throwsStateError,
        );
      }
      await denied(
        clients.firestore
            .collectionGroup('tasks')
            .get(const GetOptions(source: Source.server)),
      );
      await denied(
        clients.firestore.doc('tasks/root-write').set({'ownerId': alice}),
      );
      await denied(
        clients.firestore.doc('users/$alice/unknown/test').set({
          'ownerId': alice,
        }),
      );
    },
  );

  testWidgets('signed-out and stale sessions cannot write any collection', (
    tester,
  ) async {
    await clients.auth.signOut();
    expect(
      () =>
          OwnerDocumentStore(auth: clients.auth, firestore: clients.firestore),
      throwsStateError,
    );
    for (final record in records) {
      await expectLater(store.create(codec(record), record), throwsStateError);
      await denied(ref(record).set(writeData(record, create: true)));
      await denied(ref(record).get(const GetOptions(source: Source.server)));
    }
    await clients.auth.signInWithEmailAndPassword(
      email: emailB,
      password: password,
    );
    await expectLater(
      store.read(DocumentCodecs.tasks, 'task-1'),
      throwsStateError,
    );
    expect(() => store.newMetadata(), throwsStateError);
  });

  testWidgets(
    'rules reject malformed payloads and immutable metadata changes',
    (tester) async {
      final invalidFields = <DocumentKind, List<Map<String, dynamic>>>{
        DocumentKind.user: [
          {'timeZone': 'Mars/Olympus'},
          {'theme': 'neon'},
        ],
        DocumentKind.task: [
          {
            'repeat': {
              'frequency': 'monthly',
              'start': '2028-02-29',
              'completed': [],
            },
          },
          {'title': '   '},
          {'status': 'done'},
          {
            'tags': [1],
          },
          {'dueDate': '2026-02-30'},
        ],
        DocumentKind.course: [
          {'mode': 'personal'},
          {'credits': -1},
          {'color': 'purple'},
        ],
        DocumentKind.meeting: [
          {'weekday': 8},
          {'endMinute': 539},
          {'validFrom': '2026-02-29'},
        ],
        DocumentKind.habit: [
          {
            'weekdays': [0],
          },
          {
            'weekdays': [1, 1],
          },
          {'reminderMinute': 1440},
        ],
        DocumentKind.quickNote: [
          {'mode': 'campus'},
          {'body': ' '},
          {'taskId': 'task-1'},
        ],
        DocumentKind.project: [
          {'mode': 'campus'},
          {'title': ' '},
        ],
        DocumentKind.routine: [
          {'mode': 'campus'},
          {'type': 'unknown'},
          {'progressDate': '2026-02-29'},
          {
            'steps': {'order': [], 'items': {}},
          },
        ],
        DocumentKind.goal: [
          {'mode': 'campus'},
          {'description': ' '},
          {'targetDate': '2026-02-29'},
          {
            'milestones': {
              'order': ['missing'],
              'items': {},
            },
          },
        ],
        DocumentKind.focus: [
          {'durationSeconds': 90000},
          {'endedAt': Timestamp.fromDate(DateTime.utc(2000))},
        ],
        DocumentKind.courseResource: [
          {'url': 'file:///invalid'},
          {'url': null, 'notes': ' '},
          {'courseId': 'missing'},
        ],
        DocumentKind.calendar: [
          {'sourceId': null},
          {'endsAt': Timestamp.fromDate(DateTime.utc(2000))},
        ],
      };
      for (final c in DocumentCodecs.all) {
        final record = records.firstWhere((r) => r.kind == c.kind);
        for (final changes in [
          {'unexpectedField': true},
          {'schemaVersion': 2},
          {'createdAt': Timestamp.fromDate(DateTime.utc(2000))},
          {'updatedAt': Timestamp.fromDate(DateTime.utc(2000))},
          ...invalidFields[c.kind]!,
        ]) {
          await denied(
            ref(
              record,
            ).update({'updatedAt': FieldValue.serverTimestamp(), ...changes}),
          );
        }
        await denied(ref(record).delete());
      }
      final task = records.firstWhere((r) => r.kind == DocumentKind.task);
      await denied(
        ref(task).update({
          'mode': 'personal',
          'courseId': null,
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );
      final loaded = (await store.read(DocumentCodecs.tasks, 'personal-task'))!;
      final moved = PlanningDocument.fromFields(loaded.metadata, loaded.kind, {
        ...loaded.fields,
        'mode': 'campus',
      });
      await expectLater(
        store.update(DocumentCodecs.tasks, moved as TaskDocument),
        throwsStateError,
      );
    },
  );

  testWidgets(
    'links require existing same-owner same-mode targets, including batches',
    (tester) async {
      final task = records.firstWhere((r) => r.kind == DocumentKind.task);
      for (final courseId in [
        'missing-course',
        'bob-only-course',
        'users/$bob/courses/course-1',
      ]) {
        await denied(
          ref(task).update({
            'courseId': courseId,
            'updatedAt': FieldValue.serverTimestamp(),
          }),
        );
        final saved = (await store.read(DocumentCodecs.tasks, 'task-1'))!;
        if (!courseId.contains('/')) {
          final invalid = PlanningDocument.fromFields(
            saved.metadata,
            saved.kind,
            {...saved.fields, 'courseId': courseId},
          );
          await expectLater(
            store.update(DocumentCodecs.tasks, invalid as TaskDocument),
            throwsStateError,
          );
        }
      }
      final focus = records.firstWhere((r) => r.kind == DocumentKind.focus);
      await denied(
        ref(focus).update({
          'taskId': 'personal-task',
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );
      final calendar = records.firstWhere(
        (r) => r.kind == DocumentKind.calendar,
      );
      await denied(
        ref(calendar).update({
          'sourceType': 'habit',
          'sourceId': 'habit-1',
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );
      final course = CourseDocument(
        metadata: DocumentMetadata(id: 'batch-course', ownerId: alice),
        code: 'B',
        title: 'Batch',
        term: '2026',
      );
      final linkedTask = TaskDocument(
        metadata: DocumentMetadata(id: 'batch-task', ownerId: alice),
        mode: TaskMode.campus,
        title: 'Batch task',
        courseId: 'batch-course',
      );
      final batch = clients.firestore.batch();
      batch.set(ref(course), writeData(course, create: true));
      batch.set(ref(linkedTask), writeData(linkedTask, create: true));
      await batch.commit();
      expect(await store.read(DocumentCodecs.tasks, 'batch-task'), isNotNull);
    },
  );

  testWidgets(
    'mode queries isolate records and archiving preserves references',
    (tester) async {
      final campus = await store.list(DocumentCodecs.tasks, TaskMode.campus);
      final personal = await store.list(
        DocumentCodecs.tasks,
        TaskMode.personal,
      );
      expect(campus.every((task) => task.mode == TaskMode.campus), isTrue);
      expect(personal.map((task) => task.metadata.id), ['personal-task']);
      final task = (await store.read(DocumentCodecs.tasks, 'task-1'))!;
      await store.update(
        DocumentCodecs.tasks,
        PlanningDocument.fromFields(task.metadata, task.kind, {
          ...task.fields,
          'archived': true,
        }) as TaskDocument,
      );
      expect(
        (await store.list(
          DocumentCodecs.tasks,
          TaskMode.campus,
        )).map((t) => t.metadata.id),
        isNot(contains('task-1')),
      );
      expect(await store.read(DocumentCodecs.tasks, 'task-1'), isNotNull);
      final focus = (await store.read(DocumentCodecs.focus, 'focus-1'))!;
      await store.update(
        DocumentCodecs.focus,
        focus,
      ); // archived target remains a valid historical link
    },
  );
}
