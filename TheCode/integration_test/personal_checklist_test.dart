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
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P02 dated checklist CRUD, persistence, concurrency and isolation',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Personal checklist tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      final now = DateTime.utc(2026, 12, 4, 12);
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Personal-checklist-123!';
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
        final email = 'personal-checklist-$name-$suffix@example.test';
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
            defaultMode: TaskMode.personal,
            defaultModeSelected: true,
          ),
        );
        return store;
      }

      final store = await account('alice');
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          createApp(appConfig, firebase: clients, dashboardClock: () => now),
        );
        await tester.pumpAndSettle();
      }

      Future<void> go(String path) async {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        await tester.pumpAndSettle();
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await mount();
      await tap(find.text('Add task'));
      await tester.enterText(
        find.byType(TextFormField).first,
        'Trip checklist',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '2026-12-04');
      await tap(find.text('Add checklist item'));
      await tap(find.widgetWithText(FilledButton, 'Create task'));
      expect(find.text('Enter a checklist item.'), findsOneWidget);
      expect(
        await store.list(DocumentCodecs.tasks, TaskMode.personal),
        isEmpty,
      );
      await tester.enterText(find.byType(TextFormField).last, 'Passport');
      await tap(find.text('Add checklist item'));
      await tester.enterText(find.byType(TextFormField).last, 'Tickets');
      await tap(find.widgetWithText(FilledButton, 'Create task'));
      expect(find.text('0 of 2 checklist items complete'), findsOneWidget);
      final saved = (await store.list(
        DocumentCodecs.tasks,
        TaskMode.personal,
      )).single;
      final id = saved.metadata.id;
      expect(saved.dueDate, '2026-12-04');
      await tap(find.text('Trip checklist'));
      await tap(find.text('Passport'));
      expect(find.text('1 of 2 checklist items complete'), findsOneWidget);
      await go('/personal');
      expect(find.text('1 of 2 checklist items complete'), findsOneWidget);
      await mount();
      expect(find.text('1 of 2 checklist items complete'), findsOneWidget);
      await go('/personal/tasks/$id');
      await tap(find.text('Passport'));
      expect(find.text('0 of 2 checklist items complete'), findsOneWidget);
      await tap(find.widgetWithText(FilledButton, 'Edit task'));
      await tap(find.text('Remove item 2'));
      await tester.enterText(find.byType(TextFormField).last, 'Valid passport');
      await tester.enterText(find.byType(TextFormField).at(1), '2026-12-05');
      await tap(find.widgetWithText(FilledButton, 'Save changes'));
      expect(find.text('Valid passport'), findsOneWidget);
      await go('/personal');
      expect(find.text('Trip checklist'), findsNothing);
      await mount();
      await go('/personal/tasks/$id');
      expect(find.text('Valid passport'), findsOneWidget);
      expect(find.text('Due 2026-12-05'), findsOneWidget);

      final repository = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      ).read(taskRepositoryProvider);
      final stale = (await repository.fetchTasks(TaskMode.personal)).single;
      final reference = clients.firestore.doc(
        'users/${store.ownerId}/tasks/$id',
      );
      final remote = TaskChecklist([
        stale.checklist.items.single.copyWith(title: 'Remote passport edit'),
      ]);
      await reference.update({
        'notes': 'Remote notes',
        'checklist': remote.toFields(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await repository.setChecklistItem(
        id: id,
        itemId: stale.checklist.items.single.id,
        completed: true,
      );
      var current = (await reference.get(
        const GetOptions(source: Source.server),
      )).data()!;
      expect(current['notes'], 'Remote notes');
      expect(
        (current['checklist']['items'] as Map).values.single['title'],
        'Remote passport edit',
      );
      expect(
        (current['checklist']['items'] as Map).values.single['completed'],
        true,
      );
      await expectLater(
        repository.updateTask(
          stale.copyWith(checklist: const TaskChecklist.empty()),
          expectedChecklist: stale.checklist,
        ),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.conflict,
          ),
        ),
      );
      await repository.setTaskStatus(
        id: id,
        mode: TaskMode.personal,
        status: TaskStatus.completed,
      );
      current = (await reference.get(const GetOptions(source: Source.server)))
          .data()!;
      expect(
        (current['checklist']['items'] as Map).values.single['completed'],
        true,
      );
      await go('/campus/tasks');
      expect(find.text('Trip checklist'), findsNothing);
      await go('/personal/tasks/$id');
      await tap(find.widgetWithText(TextButton, 'Delete task'));
      await tap(find.widgetWithText(FilledButton, 'Delete task'));
      expect(
        (await reference.get(const GetOptions(source: Source.server)))
            .data()!['archived'],
        true,
      );
      await expectLater(
        repository.setChecklistItem(
          id: id,
          itemId: stale.checklist.items.single.id,
          completed: false,
        ),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.notFound,
          ),
        ),
      );
      await mount();
      await go('/personal/tasks/$id');
      expect(find.text('Task not found'), findsOneWidget);

      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/tasks');
      expect(find.text('Trip checklist'), findsNothing);
      await expectLater(
        reference.get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()),
      );
      await expectLater(
        repository.setChecklistItem(
          id: id,
          itemId: stale.checklist.items.single.id,
          completed: false,
        ),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.unauthenticated,
          ),
        ),
      );
    },
  );
}
