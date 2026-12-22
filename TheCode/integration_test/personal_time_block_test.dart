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
import 'package:tarteeb/app/home_screen.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P04/FR-P05/FR-I01 Personal blocks and confirmed conflicts survive reload',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Time block tests require emulators; live projects are forbidden.',
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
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
        final email = 'personal-block-$name-$suffix@example.test';
        await clients.auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        emails.add(email);
        final store = OwnerDocumentStore(
          auth: clients.auth,
          firestore: clients.firestore,
        );
        // Establish the emulator connection before the first timed transaction.
        expect(await store.read(DocumentCodecs.users, store.ownerId), isNull);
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
      // Firestore transactions can outlast a frame with no scheduled animation.
      Future<void> waitFor(Finder finder) async {
        final limit = DateTime.now().add(const Duration(seconds: 30));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        expect(finder, findsOneWidget);
      }

      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          createApp(appConfig, firebase: clients, dashboardClock: () => now),
        );
        await tester.pumpAndSettle();
        await waitFor(find.byType(HomeScreen));
      }

      Future<void> go(String path) async {
        GoRouter.of(tester.element(find.byType(HomeScreen))).go(path);
        await tester.pumpAndSettle();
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

      const title = 'Quiet reading';
      await mount();
      await go('/personal/calendar');
      await tap(find.text('Day'));
      await tap(find.text('Add time block'));
      Future<void> enter(String label, String value) async {
        final field = find.widgetWithText(TextFormField, label);
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, value);
      }

      await enter('Title', '  $title  ');
      await enter('Start time', '13:00');
      await enter('End time', '13:00');
      await tap(find.text('Save time block'));
      expect(find.text('End must be later than start.'), findsOneWidget);
      final events = clients.firestore.collection(
        'users/${store.ownerId}/calendarEvents',
      );
      const server = GetOptions(source: Source.server);
      expect(
        (await events.where('mode', isEqualTo: 'personal').get(server)).docs,
        isEmpty,
      );
      await enter('End time', '15:00');
      await tap(find.text('Save time block'));
      await waitFor(find.text(title));
      final saved =
          (await events.where('mode', isEqualTo: 'personal').get(server))
              .docs
              .single;
      expect(saved['ownerId'], store.ownerId);
      expect(saved['title'], title);
      expect(saved['sourceType'], isNull);
      expect(saved['sourceId'], isNull);
      expect(saved['timeZone'], 'Africa/Cairo');
      expect(
        (saved['startsAt'] as Timestamp).toDate().toUtc(),
        DateTime.utc(2026, 12, 4, 11),
      );
      expect(
        (saved['endsAt'] as Timestamp).toDate().toUtc(),
        DateTime.utc(2026, 12, 4, 13),
      );

      await mount();
      await go('/personal/planner');
      await waitFor(find.text(title));
      expect(find.text('2026-12-04 13:00 – 2026-12-04 15:00'), findsOneWidget);
      await go('/personal');
      await tester.scrollUntilVisible(
        find.text(title),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Ongoing'), findsOneWidget);

      // A Personal task with a separate deadline still occupies its interval.
      // Add it after opening the form to exercise the fresh pre-save check.
      await go('/personal/planner');
      await tap(find.text('Add time block'));
      await enter('Title', 'Evening walk');
      await enter('Start time', '16:00');
      await enter('End time', '17:00');
      final task = TaskDocument(
        metadata: store.newMetadata(),
        mode: TaskMode.personal,
        title: 'Pick up groceries',
        dueDate: '2026-12-10',
        startsAt: DateTime.utc(2026, 12, 4, 14, 30),
        endsAt: DateTime.utc(2026, 12, 4, 15, 30),
      );
      await store.create(DocumentCodecs.tasks, task);
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: store.newMetadata(),
          mode: TaskMode.campus,
          title: 'Campus rehearsal',
          startsAt: task.startsAt,
          endsAt: task.endsAt,
        ),
      );
      const overlap = '2026-12-04 16:30–17:00 · Africa/Cairo';
      await tap(find.text('Save time block'));
      await waitFor(find.text('Schedule conflict'));
      expect(find.text('Campus rehearsal'), findsNothing);
      await waitFor(find.text(overlap));
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(task.title),
        ),
        findsOneWidget,
      );
      await tap(find.text('Adjust time'));
      expect((await events.get(server)).docs, hasLength(1));
      await tap(find.text('Save time block'));
      await waitFor(find.text('Schedule conflict'));
      // Another device edits the conflicting task while the warning is open.
      final loaded = (await store.read(
        DocumentCodecs.tasks,
        task.metadata.id,
      ))!;
      await store.update(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: loaded.metadata,
          mode: TaskMode.personal,
          title: 'Collect package',
          dueDate: loaded.dueDate,
          startsAt: loaded.startsAt,
          endsAt: loaded.endsAt,
        ),
      );
      await tap(find.text('Keep both'));
      await waitFor(find.textContaining('Your schedule changed'));
      await waitFor(find.text('Collect package'));
      expect((await events.get(server)).docs, hasLength(1));
      await tap(find.text('Keep both'));
      await waitFor(find.text('1 schedule conflict'));
      expect((await events.get(server)).docs, hasLength(2));
      final original = await clients.firestore
          .doc('users/${store.ownerId}/tasks/${task.metadata.id}')
          .get(server);
      expect(
        (original['startsAt'] as Timestamp).toDate().toUtc(),
        task.startsAt,
      );
      expect((original['endsAt'] as Timestamp).toDate().toUtc(), task.endsAt);
      expect(original['dueDate'], task.dueDate);
      expect(original['title'], 'Collect package');

      await mount();
      await go('/personal');
      await tester.scrollUntilVisible(
        find.text('1 schedule conflict'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await waitFor(find.text('1 schedule conflict'));
      await waitFor(find.text(overlap));
      await go('/personal/calendar');
      await tap(find.text('Day'));
      await waitFor(find.text(overlap));
      await go('/personal/planner');
      await waitFor(find.text(overlap));
      await go('/campus/calendar');
      expect(find.text('1 schedule conflict'), findsNothing);
      expect(find.text('Campus calendar'), findsOneWidget);
      expect(find.text('Add time block'), findsNothing);
      expect(find.text(title), findsNothing);

      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/planner');
      await waitFor(find.text('Add time block'));
      expect(find.text('1 schedule conflict'), findsNothing);
      expect(find.text('Evening walk'), findsNothing);
      expect(find.text(title), findsNothing);
      await expectLater(
        saved.reference.get(server),
        throwsA(isA<FirebaseException>()),
      );
    },
  );
}
