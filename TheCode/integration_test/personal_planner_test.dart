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
    'FR-P03 daily/weekly scheduling persists and isolates owners and modes',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Personal planner tests require emulators; live projects are forbidden.',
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
        final email = 'personal-planner-$name-$suffix@example.test';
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
            timeZone: 'Africa/Cairo',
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

      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: DocumentMetadata(
            id: 'planner-task',
            ownerId: store.ownerId,
          ),
          mode: TaskMode.personal,
          title: 'Plan groceries',
          dueDate: '2026-12-10',
          checklist: TaskChecklist([
            const ChecklistItem(id: 'step', title: 'List', isCompleted: true),
          ]),
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: DocumentMetadata(id: 'campus-task', ownerId: store.ownerId),
          mode: TaskMode.campus,
          title: 'Campus-only task',
        ),
      );
      final reference = clients.firestore.doc(
        'users/${store.ownerId}/tasks/planner-task',
      );
      Finder field(String label) => find.widgetWithText(TextFormField, label);
      Future<void> enter(String label, String value) async {
        await tester.ensureVisible(field(label));
        await tester.pumpAndSettle();
        await tester.enterText(field(label), value);
      }

      await mount();
      await tap(find.text('Open planner'));
      expect(find.text('Time zone: Africa/Cairo'), findsOneWidget);
      expect(find.text('Campus-only task'), findsNothing);
      await tap(find.text('Schedule'));
      await enter('Start date', '2026-12-04');
      await enter('Start time', '13:00');
      await enter('End date', '2026-12-04');
      await enter('End time', '12:00');
      await tap(find.text('Save plan'));
      expect(find.text('End must be later than start.'), findsOneWidget);
      await enter('End time', '14:00');
      await tap(find.text('Save plan'));
      var saved = (await reference.get(const GetOptions(source: Source.server)))
          .data()!;
      expect(
        (saved['startsAt'] as Timestamp).toDate().toUtc(),
        DateTime.utc(2026, 12, 4, 11),
      );
      expect(saved['dueDate'], '2026-12-10');
      expect(find.text('Reschedule'), findsOneWidget);
      await go('/personal');
      expect(find.text('Plan groceries'), findsOneWidget);
      await mount();
      await go('/personal/planner');
      expect(find.text('Reschedule'), findsOneWidget);
      await tap(find.text('Week'));
      expect(find.text('Plan groceries'), findsOneWidget);
      // Another client edits fields while this planner still holds its old snapshot.
      await reference.update({
        'notes': 'New notes from another client',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await tap(find.text('Reschedule'));
      await enter('Start date', '2026-12-05');
      await enter('End date', '2026-12-05');
      await tap(find.text('Save plan'));
      saved = (await reference.get(const GetOptions(source: Source.server)))
          .data()!;
      expect(
        (saved['startsAt'] as Timestamp).toDate().toUtc(),
        DateTime.utc(2026, 12, 5, 11),
      );
      expect(saved['notes'], 'New notes from another client');
      expect(saved['dueDate'], '2026-12-10');
      expect(saved['checklist']['items']['step']['completed'], true);
      await go('/campus/tasks');
      expect(find.text('Plan groceries'), findsNothing);
      await mount();
      await go('/personal/planner');
      expect(find.text('Plan groceries'), findsNothing);
      await tap(find.byTooltip('Next day'));
      expect(find.text('Plan groceries'), findsOneWidget);
      await tap(find.text('Reschedule'));
      await tap(find.text('Remove time block'));
      await tap(find.widgetWithText(FilledButton, 'Remove time block'));
      saved = (await reference.get(const GetOptions(source: Source.server)))
          .data()!;
      expect(saved['startsAt'], isNull);
      expect(saved['endsAt'], isNull);
      expect(saved['archived'], false);
      await mount();
      await go('/personal/planner');
      expect(find.text('Schedule'), findsOneWidget);
      final repository = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      ).read(taskRepositoryProvider);
      await expectLater(
        repository.setPersonalSchedule(
          id: 'campus-task',
          start: null,
          end: null,
        ),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.notFound,
          ),
        ),
      );
      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/planner');
      expect(find.text('Plan groceries'), findsNothing);
      await expectLater(
        reference.get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()),
      );
      await expectLater(
        repository.setPersonalSchedule(
          id: 'planner-task',
          start: null,
          end: null,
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
