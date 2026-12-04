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
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P01 daily dashboard restores saved records and isolates modes/accounts',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Personal dashboard tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      var now = DateTime.utc(2026, 12, 1, 12);
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Personal-dashboard-123!';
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
        final email = 'personal-day-$name-$suffix@example.test';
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
      DocumentMetadata meta(String id) =>
          DocumentMetadata(id: id, ownerId: store.ownerId);
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('today'),
          mode: TaskMode.personal,
          title: 'Saved daily task',
          dueDate: '2026-12-01',
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('tomorrow'),
          mode: TaskMode.personal,
          title: 'Tomorrow task',
          dueDate: '2026-12-02',
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('campus'),
          mode: TaskMode.campus,
          title: 'Campus private task',
          dueDate: '2026-12-01',
        ),
      );
      await store.create(
        DocumentCodecs.calendar,
        CalendarDocument(
          metadata: meta('morning'),
          mode: TaskMode.personal,
          title: 'Saved morning event',
          startsAt: DateTime.utc(2026, 12, 1, 8),
          endsAt: DateTime.utc(2026, 12, 1, 9),
          timeZone: 'UTC',
        ),
      );
      await store.create(
        DocumentCodecs.habits,
        HabitDocument(
          metadata: meta('untimed'),
          title: 'Saved untimed habit',
          weekdays: [2],
          timeZone: 'UTC',
          startDate: '2026-12-01',
        ),
      );
      await store.create(
        DocumentCodecs.habits,
        HabitDocument(
          metadata: meta('elapsed'),
          title: 'Saved morning habit',
          weekdays: [2],
          reminderMinute: 480,
          timeZone: 'UTC',
          startDate: '2026-12-01',
        ),
      );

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
        // Keyboard dismissal and validation can move the form's submit button.
        await tester.pumpAndSettle();
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      void expectDay() {
        expect(find.text('Your personal day'), findsOneWidget);
        expect(find.text('Saved daily task'), findsOneWidget);
        expect(find.text('Saved morning event'), findsOneWidget);
        expect(find.text('Ended'), findsOneWidget);
        expect(find.text('Saved untimed habit'), findsOneWidget);
        expect(find.text('Saved morning habit'), findsOneWidget);
        expect(find.text('Tomorrow task'), findsNothing);
        expect(find.text('Campus private task'), findsNothing);
      }

      await mount();
      expectDay();
      await tap(find.text('Saved daily task'));
      await tap(find.widgetWithText(OutlinedButton, 'Mark complete'));
      await go('/personal');
      expect(find.text('1 of 1 today’s tasks completed'), findsOneWidget);
      await mount();
      expectDay();
      expect(find.text('1 of 1 today’s tasks completed'), findsOneWidget);
      final saved = await clients.firestore
          .doc('users/${store.ownerId}/tasks/today')
          .get(const GetOptions(source: Source.server));
      expect(saved.data()!['status'], 'completed');

      // The dashboard's Add task shortcut uses the existing validated form.
      await tap(find.text('Add task'));
      await tap(find.widgetWithText(FilledButton, 'Create task'));
      expect(find.text('Enter a task title.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).first,
        'Created from daily dashboard',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '2026-12-01');
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await tap(find.widgetWithText(FilledButton, 'Create task'));
      await go('/personal');
      expect(find.text('Created from daily dashboard'), findsOneWidget);
      await mount();
      expect(find.text('Created from daily dashboard'), findsOneWidget);

      await go('/campus');
      expect(find.text('Campus private task'), findsOneWidget);
      expect(find.text('Saved untimed habit'), findsNothing);
      expect(find.text('Saved morning event'), findsNothing);
      await go('/personal');
      expectDay();

      now = DateTime.utc(2026, 12, 2, 0, 1);
      await mount();
      expect(find.text('Tomorrow task'), findsOneWidget);
      expect(find.text('Saved daily task'), findsNothing);
      expect(find.text('Saved morning event'), findsNothing);
      expect(find.text('Saved untimed habit'), findsNothing);
      expect(find.text('Earlier overdue tasks'), findsOneWidget);

      await clients.auth.signOut();
      await account('bob');
      await mount();
      expect(find.text('No personal events today.'), findsOneWidget);
      expect(find.text('No habit actions scheduled today.'), findsOneWidget);
      expect(find.text('Created from daily dashboard'), findsNothing);
      expect(find.text('Tomorrow task'), findsNothing);
    },
  );
}
