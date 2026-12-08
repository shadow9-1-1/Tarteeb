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
import 'package:tarteeb/core/widgets/app_text_field.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S09 extended fields persist in both modes and stay owner scoped',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Task attribute tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Task-attributes-test-123!';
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
        final email = 'task-attributes-$name-$suffix@example.test';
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

      final store = await account('alice');
      final uid = store.ownerId;
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(createApp(appConfig, firebase: clients));
        await tester.pumpAndSettle();
      }

      Future<void> go(String path) async {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
        await tester.pumpAndSettle();
      }

      Future<void> tap(String label) async {
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        await tester.pumpAndSettle();
        final finder = find.text(label).last;
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Finder field(String label) => find.descendant(
        of: find.widgetWithText(AppTextField, label),
        matching: find.byType(TextFormField),
      );
      Future<void> enter(String label, String value) async {
        await tester.ensureVisible(field(label));
        await tester.pumpAndSettle();
        await tester.enterText(field(label), value);
        await tester.pumpAndSettle();
      }

      await mount();
      final ids = <TaskMode, String>{};
      for (final mode in TaskMode.values) {
        await go('/${mode.name}/tasks/new');
        await enter('Task title', '${mode.name} extended task');
        await enter('Description (optional)', 'Detailed instructions');
        await enter('Category (optional)', ' Study ');
        await tap('Add tag');
        await enter('Tag 1', 'exam, prep');
        await tap('Add tag');
        await enter('Tag 2', 'العربية');
        await enter('Estimated effort (minutes, optional)', '45');
        await enter('Start date', '2026-12-08');
        await enter('Start time', '10:00');
        await enter('End date', '2026-12-08');
        await enter('End time', '11:00');
        await tap('Create task');
        final document = (await store.list(DocumentCodecs.tasks, mode)).single;
        ids[mode] = document.metadata.id;
        expect(document.notes, 'Detailed instructions');
        expect(document.category, 'Study');
        expect(document.tags, ['exam, prep', 'العربية']);
        expect(document.estimatedMinutes, 45);
        expect(
          document.endsAt!.difference(document.startsAt!),
          const Duration(hours: 1),
        );
        await mount();
        await go('/${mode.name}/tasks/${document.metadata.id}');
        expect(find.text('Category: Study'), findsOneWidget);
        expect(find.text('Estimated effort: 45 minutes'), findsOneWidget);
        expect(find.text('Detailed instructions'), findsOneWidget);
        expect(find.text('exam, prep'), findsOneWidget);
        // Status/schedule patches must not erase the newly editable attributes.
        final repository = ProviderScope.containerOf(
          tester.element(find.byType(Scaffold).first),
        ).read(taskRepositoryProvider);
        await repository.setTaskStatus(
          id: document.metadata.id,
          mode: mode,
          status: TaskStatus.inProgress,
        );
        if (mode == TaskMode.personal) {
          await repository.setPersonalSchedule(
            id: document.metadata.id,
            start: DateTime.utc(2026, 12, 9, 10),
            end: DateTime.utc(2026, 12, 9, 12),
          );
        }
        final updated = (await repository.fetchTasks(mode)).single;
        expect(updated.category, 'Study');
        expect(updated.tags, ['exam, prep', 'العربية']);
        expect(updated.estimatedMinutes, 45);
        await mount();
        await go('/${mode.name}/tasks/${document.metadata.id}/edit');
        expect(
          tester
              .widget<TextFormField>(field('Category (optional)'))
              .controller!
              .text,
          'Study',
        );
        await enter('Category (optional)', 'Work');
        await enter('Estimated effort (minutes, optional)', '60');
        await tap('Remove tag 1');
        await tap('Save changes');
        final changed = (await store.list(DocumentCodecs.tasks, mode)).single;
        expect(changed.category, 'Work');
        expect(changed.tags, ['العربية']);
        expect(changed.estimatedMinutes, 60);
        await tap('Edit task');
        await enter('Description (optional)', '');
        await enter('Category (optional)', '');
        await enter('Estimated effort (minutes, optional)', '');
        await tap('Remove tag 1');
        for (final label in [
          'Start date',
          'Start time',
          'End date',
          'End time',
        ]) {
          await enter(label, '');
        }
        await tap('Save changes');
        await mount();
        await go('/${mode.name}/tasks/${document.metadata.id}');
        expect(find.text('No description yet.'), findsOneWidget);
        expect(find.textContaining('Estimated effort:'), findsNothing);
        final cleared = (await store.list(DocumentCodecs.tasks, mode)).single;
        expect(cleared.notes, '');
        expect(cleared.category, isNull);
        expect(cleared.tags, isEmpty);
        expect(cleared.estimatedMinutes, isNull);
        expect(cleared.startsAt, isNull);
        expect(cleared.endsAt, isNull);
        final other = mode == TaskMode.campus
            ? TaskMode.personal
            : TaskMode.campus;
        await go('/${other.name}/tasks/${document.metadata.id}');
        expect(find.text('Task not found'), findsOneWidget);
      }
      await clients.auth.signOut();
      await account('bob');
      await mount();
      for (final entry in ids.entries) {
        await go('/${entry.key.name}/tasks/${entry.value}');
        expect(find.text('Task not found'), findsOneWidget);
        await expectLater(
          clients.firestore
              .doc('users/$uid/tasks/${entry.value}')
              .get(const GetOptions(source: Source.server)),
          throwsA(isA<FirebaseException>()),
        );
      }
      expect(tester.takeException(), isNull);
    },
  );
}
