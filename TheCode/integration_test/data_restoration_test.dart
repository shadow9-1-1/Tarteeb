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
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/widgets/app_button.dart';
import 'package:tarteeb/core/widgets/app_text_field.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/application/planning_session.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../test/support/planning_documents.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S18 restores every owner record after logout/login and rejects old sessions',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Use config/emulator.json; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      const password = 'Emulator-restoration-only-123!';
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final aliceEmail = 'restore-a-$suffix@example.test';
      final bobEmail = 'restore-b-$suffix@example.test';
      final created = <String>[];
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        for (final email in created) {
          await clients.auth.signInWithEmailAndPassword(
            email: email,
            password: password,
          );
          await clients.auth.currentUser!.delete();
        }
        await clients.auth.signOut();
      });
      await clients.auth.signOut();
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(createApp(appConfig, firebase: clients));
        await tester.pumpAndSettle();
      }

      ProviderContainer container() =>
          ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      GoRouter router() =>
          tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
              as GoRouter;
      Future<void> tap(Finder finder) async {
        await tester.pumpAndSettle();
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> register(String email) async {
        router().go('/register');
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, email);
        await tester.enterText(find.byType(TextFormField).last, password);
        await tap(find.text('Create account'));
        created.add(email);
        await tap(find.text('Campus'));
        await tap(find.text('Save default mode'));
      }

      Future<void> createTask(String title) async {
        router().go('/campus/tasks/new');
        await tester.pumpAndSettle();
        final input = find.descendant(
          of: find.widgetWithText(AppTextField, 'Task title'),
          matching: find.byType(TextFormField),
        );
        await tester.enterText(input, title);
        await tap(find.widgetWithText(AppButton, 'Create task'));
        expect(
          router().routeInformationProvider.value.uri.path,
          '/campus/tasks',
        );
        await tester.scrollUntilVisible(
          find.text(title),
          120,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text(title), findsOneWidget);
      }

      Future<Map<String, Object?>> snapshot(
        PlanningRepositories repositories,
      ) async {
        final data = <String, Object?>{};
        void add(PlanningDocument record) {
          expect(record.metadata.ownerId, repositories.profile.ownerId);
          expect(record.metadata.hasPendingTimestamps, isFalse);
          data['${record.kind.name}/${record.metadata.id}'] = {
            ...record.fields,
            'createdAt': record.metadata.createdAt,
            'updatedAt': record.metadata.updatedAt,
          };
        }

        add((await repositories.profile.fetch())!);
        for (final repository in <ModeRepository<PlanningDocument>>[
          repositories.tasks,
          repositories.courses,
          repositories.meetings,
          repositories.habits,
          repositories.focus,
          repositories.calendar,
        ]) {
          for (final mode in TaskMode.values) {
            for (final record in await repository.list(mode)) {
              expect(record.mode, mode);
              expect(record.archived, isFalse);
              add(record);
            }
          }
        }
        return data;
      }

      final endedSession = throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.unauthenticated,
        ),
      );
      await mount();
      await register(aliceEmail);
      final alice = clients.auth.currentUser!.uid;
      await createTask('Alice UI record');
      final oldRepositories = container().read(planningRepositoriesProvider);
      final oldTasks = container().read(taskRepositoryProvider);
      final oldSession = container().read(planningSessionProvider);
      final store = OwnerDocumentStore(
        auth: clients.auth,
        firestore: clients.firestore,
        sessionIsCurrent: () => oldSession.active,
      );
      for (final record in sampleDocuments(
        alice,
        resolved: false,
      ).where((r) => r.kind != DocumentKind.user)) {
        final codec = DocumentCodecs.all.singleWhere(
          (c) => c.kind == record.kind,
        );
        await store.create(codec, record);
      }
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: DocumentMetadata(id: 'archived-record', ownerId: alice),
          mode: TaskMode.campus,
          title: 'Archived record',
          archived: true,
        ),
      );
      final before = await snapshot(oldRepositories);
      expect(
        before,
        hasLength(11),
      ); // Profile + nine planning fixtures + UI task.
      await tap(find.byTooltip('Sign out'));
      expect(oldSession.active, isFalse);
      await expectLater(
        oldRepositories.tasks.list(TaskMode.campus),
        endedSession,
      );
      expect(find.text('Alice UI record'), findsNothing);
      await register(bobEmail);
      await createTask('Bob UI record');
      final bobData = await snapshot(
        container().read(planningRepositoriesProvider),
      );
      expect(bobData, hasLength(2)); // Only Bob's profile and task.
      expect(bobData.values.toString(), isNot(contains('Alice UI record')));
      await expectLater(oldTasks.fetchTasks(TaskMode.campus), endedSession);
      await tap(find.byTooltip('Sign out'));
      router().go('/sign-in');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, aliceEmail);
      await tester.enterText(find.byType(TextFormField).last, password);
      await tap(find.text('Sign in'));
      expect(clients.auth.currentUser!.uid, alice);
      final restored = container().read(planningRepositoriesProvider);
      expect(await snapshot(restored), before);
      // Even with the same UID authenticated again, old read/write handles stay dead.
      await expectLater(
        oldRepositories.tasks.list(TaskMode.campus),
        endedSession,
      );
      await expectLater(
        oldTasks.createTask(mode: TaskMode.campus, title: 'Stale write'),
        endedSession,
      );
      await expectLater(
        oldRepositories.tasks.update(
          (await restored.tasks.list(TaskMode.campus)).first,
        ),
        endedSession,
      );
      router().go('/campus/tasks');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Alice UI record'),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Alice UI record'), findsOneWidget);
      expect(find.text('Bob UI record'), findsNothing);
      router().go('/personal/tasks');
      await tester.pumpAndSettle();
      expect(find.text('Groceries'), findsOneWidget);
      expect(find.text('Alice UI record'), findsNothing);
      // Recreate the whole app and its provider graph, retaining only Firebase data.
      await mount();
      expect(
        await snapshot(container().read(planningRepositoriesProvider)),
        before,
      );
      final currentStore = OwnerDocumentStore(
        auth: clients.auth,
        firestore: clients.firestore,
      );
      expect(
        (await currentStore.read(
          DocumentCodecs.tasks,
          'archived-record',
        ))!.archived,
        isTrue,
      );
    },
  );
}
