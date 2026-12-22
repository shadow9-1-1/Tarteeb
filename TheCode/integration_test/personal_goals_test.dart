import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/features/personal/presentation/goal_progress_view.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P08/FR-P09 goal edits and milestone progress survive reload for their owner',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError('Goal tests require Firebase emulators.');
      }
      final clients = (await initializeFirebase(config))!;
      final now = DateTime.utc(2026, 12, 4, 23, 30);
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
        final email = 'personal-goals-$name-$suffix@example.test';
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

      // Firestore transactions can outlast a frame with no scheduled animation.
      Future<void> waitFor(Finder finder) async {
        final limit = DateTime.now().add(const Duration(seconds: 30));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        expect(finder, findsOneWidget);
      }

      Future<void> tap(Finder finder) async {
        await waitFor(finder);
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        await tester.pumpAndSettle();
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> checkProgress(int? percentage) async {
        final view = find.byType(GoalProgressView);
        await waitFor(
          find.descendant(
            of: view,
            matching: find.text(
              percentage == null ? 'No milestones yet' : '$percentage%',
            ),
          ),
        );
        final bar = find.descendant(
          of: view,
          matching: find.byType(LinearProgressIndicator),
        );
        if (percentage == null) {
          expect(bar, findsNothing);
          expect(
            find.descendant(of: view, matching: find.textContaining('%')),
            findsNothing,
          );
        } else {
          expect(
            tester.widget<LinearProgressIndicator>(bar).value,
            percentage / 100,
          );
        }
      }

      Future<void> enter(int index, String value) async {
        final field = find.byType(TextFormField).at(index);
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
      }

      const title = 'Read a novel';
      const updated = 'Read a mystery';
      await mount();
      await go('/personal');
      await tap(find.text('Goals'));
      await waitFor(find.text('No goals yet. Add a goal to get started.'));
      await tap(find.text('Add goal'));
      await enter(0, title);
      await enter(1, 'Finish a book');
      await enter(2, '2026-12-05');
      await tap(find.text('Add milestone'));
      await enter(3, 'Choose a book');
      await tap(find.text('Add milestone'));
      await enter(4, 'Read the book');
      await tap(find.text('Save goal'));
      // Midnight has passed in Cairo but not in UTC.
      await waitFor(find.text('Due today · 2026-12-05'));
      await checkProgress(0);
      final original = (await store.list(
        DocumentCodecs.goals,
        TaskMode.personal,
      )).single;
      expect(original.milestones.completed, 0);
      await tap(find.text('Choose a book'));
      await waitFor(find.text('1 of 2 milestones complete'));
      await checkProgress(50);
      await tap(find.text('Edit goal'));
      await enter(0, updated);
      await enter(1, 'Finish a mystery this month');
      await enter(2, '2026-12-31');
      await enter(3, 'Pick a mystery');
      await tap(find.text('Save goal'));
      await waitFor(find.text('Target 2026-12-31'));
      await waitFor(find.text(updated));

      await mount();
      await go('/personal');
      await waitFor(find.text(updated));
      await checkProgress(50);
      await tap(find.text('Goals'));
      await waitFor(find.text('Target 2026-12-31'));
      await checkProgress(50);
      expect(find.text('Finish a mystery this month'), findsOneWidget);
      await waitFor(find.text('Pick a mystery'));
      expect(
        tester
            .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
            .value,
        isTrue,
      );
      final saved = (await store.list(
        DocumentCodecs.goals,
        TaskMode.personal,
      )).single;
      expect(saved.metadata.id, original.metadata.id);
      expect(saved.metadata.ownerId, store.ownerId);
      expect(
        saved.milestones.items.first.id,
        original.milestones.items.first.id,
      );
      expect(saved.milestones.items.first.isCompleted, isTrue);
      expect(saved.milestones.items.last.isCompleted, isFalse);
      expect(saved.targetDate, '2026-12-31');
      expect(await store.list(DocumentCodecs.goals, TaskMode.campus), isEmpty);

      await tap(find.text('Read the book'));
      await checkProgress(100);
      await tap(find.text('Read the book'));
      await checkProgress(50);
      await tap(find.text('Edit goal'));
      await tap(find.text('Remove milestone 2'));
      await tap(find.text('Remove milestone 1'));
      await tap(find.text('Save goal'));
      await waitFor(find.text('Add a milestone to track progress.'));
      await checkProgress(null);
      await mount();
      await go('/personal');
      await waitFor(find.text(updated));
      await checkProgress(null);

      await go('/campus');
      expect(find.byType(GoalProgressView), findsNothing);
      expect(find.text(updated), findsNothing);
      expect(find.text('Goals'), findsNothing);
      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/goals');
      await waitFor(find.text('No goals yet. Add a goal to get started.'));
      expect(find.text(updated), findsNothing);
      expect(find.byType(GoalProgressView), findsNothing);
      await expectLater(
        clients.firestore
            .doc('users/${store.ownerId}/goals/${saved.metadata.id}')
            .get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()),
      );
    },
  );
}
