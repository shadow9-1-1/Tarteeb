import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S06 same uid round trip, owner persistence and mode isolation',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Mode switching tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Mode-switch-test-123!';
      final emails = <String>[];
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        for (final email in emails) {
          await clients.auth.signInWithEmailAndPassword(
            email: email,
            password: password,
          );
          await clients.auth.currentUser!.delete();
        }
        await clients.auth.signOut();
      });
      await clients.auth.signOut();
      Future<OwnerDocumentStore> account(String name) async {
        final email = 'mode-switch-$name-$suffix@example.test';
        await clients.auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        emails.add(email);
        final store = OwnerDocumentStore(
          auth: clients.auth,
          firestore: clients.firestore,
        );
        await store.create(
          DocumentCodecs.users,
          UserDocument(
            metadata: store.newMetadata(profile: true),
            displayName: name,
            timeZone: 'UTC',
            defaultMode: TaskMode.campus,
            defaultModeSelected: true,
          ),
        );
        return store;
      }

      final alice = await account('alice');
      final uid = clients.auth.currentUser!.uid;
      final campus = TaskDocument(
        metadata: alice.newMetadata(),
        mode: TaskMode.campus,
        title: 'Campus only record',
      );
      final personal = TaskDocument(
        metadata: alice.newMetadata(),
        mode: TaskMode.personal,
        title: 'Personal only record',
      );
      await alice.create(DocumentCodecs.tasks, campus);
      await alice.create(DocumentCodecs.tasks, personal);
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(createApp(appConfig, firebase: clients));
        await tester.pumpAndSettle();
      }

      GoRouter router() =>
          GoRouter.of(tester.element(find.byType(Scaffold).first));
      Future<void> go(String path) async {
        router().go(path);
        await tester.pumpAndSettle();
      }

      Future<void> switchTo(String label) async {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(clients.auth.currentUser!.uid, uid);
      }

      Future<Map<String, dynamic>> profile() async =>
          (await clients.firestore
                  .doc('users/$uid')
                  .get(const GetOptions(source: Source.server)))
              .data()!;
      final before = await profile();
      await mount();
      await go('/campus/tasks');
      expect(find.text('Campus only record'), findsOneWidget);
      expect(find.text('Personal only record'), findsNothing);
      await switchTo('Personal');
      await go('/personal/tasks');
      expect(find.text('Personal only record'), findsOneWidget);
      expect(find.text('Campus only record'), findsNothing);
      expect((await profile())['lastMode'], 'personal');
      final repository = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      ).read(taskRepositoryProvider);
      expect(
        (await repository.fetchTasks(TaskMode.personal)).map((task) => task.id),
        [personal.metadata.id],
      );
      // A Campus ID under a Personal route must not expose even its detail.
      await go('/personal/tasks/${campus.metadata.id}');
      expect(find.text('Task not found'), findsOneWidget);
      expect(find.text('Campus only record'), findsNothing);
      await go('/personal/tasks');
      await mount();
      expect(clients.auth.currentUser!.uid, uid);
      expect(router().routeInformationProvider.value.uri.path, '/personal');
      await switchTo('Campus');
      await go('/campus/tasks');
      expect(find.text('Campus only record'), findsOneWidget);
      expect(find.text('Personal only record'), findsNothing);
      final after = await profile();
      expect(after['lastMode'], 'campus');
      for (final key in before.keys.where(
        (key) => key != 'updatedAt' && key != 'lastMode',
      )) {
        expect(after[key], before[key], reason: 'Switch preserves $key');
      }
      expect(
        (await alice.list(
          DocumentCodecs.tasks,
          TaskMode.campus,
        )).single.metadata.id,
        campus.metadata.id,
      );

      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/tasks');
      expect(find.text('Personal only record'), findsNothing);
      expect(find.text('Campus only record'), findsNothing);
      await expectLater(
        clients.firestore
            .doc('users/$uid')
            .get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()),
      );
      await clients.auth.signOut();
      await clients.auth.signInWithEmailAndPassword(
        email: emails.first,
        password: password,
      );
      await mount();
      expect(clients.auth.currentUser!.uid, uid);
      expect(router().routeInformationProvider.value.uri.path, '/campus');
      expect(tester.takeException(), isNull);
    },
  );
}
