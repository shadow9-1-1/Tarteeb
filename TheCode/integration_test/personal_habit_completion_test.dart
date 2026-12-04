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
import 'package:tarteeb/features/personal/application/habit_completion_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P07 dated completion is unique, private and persists with scheduled-day streak',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Habit tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      final now = DateTime.utc(2026, 12, 4, 12);
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Habit-schedule-123!';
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
        final email = 'personal-progress-$name-$suffix@example.test';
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
      Future<void> waitFor(Finder finder) async {
        final deadline = DateTime.now().add(const Duration(seconds: 20));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          finder,
          findsWidgets,
          reason: tester
              .widgetList<Text>(find.byType(Text))
              .map((text) => text.data)
              .join(' | '),
        );
        await tester.pumpAndSettle();
      }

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
        await waitFor(finder);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Finder field(String label) => find.widgetWithText(TextFormField, label);
      Future<void> enter(String label, String value) async {
        await tester.pumpAndSettle();
        await tester.ensureVisible(field(label));
        await tester.pumpAndSettle();
        await tester.tap(field(label));
        await tester.pumpAndSettle();
        await tester.enterText(field(label), value);
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextFormField>(field(label)).controller!.text,
          value,
        );
      }

      await store.create(
        DocumentCodecs.habits,
        HabitDocument(
          metadata: DocumentMetadata(id: 'reading', ownerId: store.ownerId),
          title: 'Evening reading',
          weekdays: [1, 3, 5],
          startDate: '2026-11-30',
          timeZone: 'Africa/Cairo',
        ),
      );
      final habit = (await store.list(
        DocumentCodecs.habits,
        TaskMode.personal,
      )).single;
      final records = clients.firestore.collection(
        'users/${store.ownerId}/habits/reading/completions',
      );
      await mount();
      await waitFor(find.text('Mark complete'));
      await tap(find.text('Mark complete'));
      await waitFor(find.text('Completed on 2026-12-04'));
      expect(find.text('Current streak: 1 scheduled day'), findsOneWidget);
      await go('/personal/habits');
      await waitFor(find.text('Completion date'));
      await enter('Completion date', '2026-12-02');
      await tap(find.text('Mark complete'));
      await waitFor(find.text('Current streak: 2 scheduled days'));
      await enter('Completion date', '2026-11-30');
      await tap(find.text('Mark complete'));
      await waitFor(find.text('Current streak: 3 scheduled days'));
      final repository = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      ).read(habitCompletionRepositoryProvider);
      await Future.wait([
        repository.setCompleted(habit, '2026-12-04', true, now: now),
        repository.setCompleted(habit, '2026-12-04', true, now: now),
      ]);
      var persisted = await records.get(
        const GetOptions(source: Source.server),
      );
      expect(persisted.docs.length, 3);
      expect(persisted.docs.map((doc) => doc.id).toSet(), {
        '2026-11-30',
        '2026-12-02',
        '2026-12-04',
      });
      expect(
        persisted.docs.every((doc) => doc.data()['completed'] == true),
        true,
      );
      await mount();
      await waitFor(find.text('Current streak: 3 scheduled days'));
      await go('/personal/habits');
      await waitFor(find.text('Completion date'));
      await enter('Completion date', '2026-12-02');
      await tap(find.text('Undo completion'));
      await waitFor(find.text('Current streak: 1 scheduled day'));
      persisted = await records.get(const GetOptions(source: Source.server));
      expect(persisted.docs.length, 3);
      expect(
        persisted.docs
            .singleWhere((doc) => doc.id == '2026-12-02')
            .data()['completed'],
        false,
      );
      await tap(find.text('Mark complete'));
      await waitFor(find.text('Current streak: 3 scheduled days'));
      await enter('Completion date', '2026-12-03');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Mark complete'),
            )
            .onPressed,
        isNull,
      );
      await enter('Completion date', '2026-12-07');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Mark complete'),
            )
            .onPressed,
        isNull,
      );
      // Server rules reject alternate IDs, wrong modes/owners, invalid dates,
      // unscheduled dates and dates beyond any current local day.
      final sample = (await records.doc('2026-12-04').get()).data()!;
      for (final attempt in <(String, Map<String, dynamic>)>[
        ('duplicate', {}),
        ('2026-12-03', {'date': '2026-12-03'}),
        ('2026-12-04', {'mode': 'campus'}),
        ('2026-12-04', {'ownerId': 'other'}),
        ('2026-02-30', {'date': '2026-02-30'}),
        ('9999-12-31', {'date': '9999-12-31'}),
      ]) {
        await expectLater(
          records.doc(attempt.$1).set({
            ...sample,
            ...attempt.$2,
            'createdAt': attempt.$1 == '2026-12-04'
                ? sample['createdAt']
                : FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          }),
          throwsA(isA<FirebaseException>()),
        );
      }
      await go('/campus');
      expect(find.text('Mark complete'), findsNothing);
      expect(find.text('Evening reading'), findsNothing);
      await go('/personal');
      await waitFor(find.text('Current streak: 3 scheduled days'));
      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/habits');
      await waitFor(find.text('No habits yet. Add a habit to plan your week.'));
      expect(find.text('Evening reading'), findsNothing);
      await expectLater(
        records.get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()),
      );
      await expectLater(
        repository.list('reading'),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.unauthenticated,
          ),
        ),
      );
      await expectLater(
        repository.setCompleted(habit, '2026-12-04', false, now: now),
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
