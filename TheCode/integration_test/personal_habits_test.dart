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
import 'package:tarteeb/features/personal/application/habit_providers.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P06 habit frequency, weekdays and reminder persist with expected dates',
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
        final email = 'personal-habits-$name-$suffix@example.test';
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

      Future<void> waitForSavedForm() async {
        final deadline = DateTime.now().add(const Duration(seconds: 20));
        while (find.byType(Dialog).evaluate().isNotEmpty &&
            DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          find.byType(Dialog),
          findsNothing,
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
        await tester.enterText(field(label), value);
      }

      await mount();
      await tap(find.text('Habits'));
      await tap(find.text('Add habit'));
      await tap(find.widgetWithText(FilledButton, 'Create habit'));
      expect(find.text('Enter a habit title.'), findsOneWidget);
      await enter('Habit title', 'Read daily');
      await enter('Start date', '2026-12-01');
      await enter('Reminder time', '09:15');
      await tap(find.byType(DropdownButtonFormField<String>));
      await tap(find.text('Selected weekdays').last);
      for (final label in ['Tue', 'Thu', 'Sat', 'Sun']) {
        await tap(find.widgetWithText(FilterChip, label));
      }
      await tap(find.widgetWithText(FilledButton, 'Create habit'));
      expect(find.text('3 days each week · Mon, Wed, Fri'), findsOneWidget);
      var saved = (await store.list(
        DocumentCodecs.habits,
        TaskMode.personal,
      )).single;
      expect(saved.weekdays, [1, 3, 5]);
      expect(saved.reminderMinute, 555);
      expect(saved.timeZone, 'Africa/Cairo');
      final id = saved.metadata.id;
      final reference = clients.firestore.doc(
        'users/${store.ownerId}/habits/$id',
      );
      final week = CalendarCalculator.compute(
        PlanningRecords(
          ownerId: store.ownerId,
          timeZone: 'Africa/Cairo',
          habits: [saved],
        ),
        TaskMode.personal,
        CalendarSelection(DateTime.utc(2026, 12, 4), view: CalendarView.week),
      );
      expect(
        week.days.where((day) => day.entries.isNotEmpty).map((day) => day.key),
        ['2026-12-02', '2026-12-04'],
      );
      expect(week.days.last.entries, isEmpty);
      await go('/personal');
      await waitFor(find.text('Read daily'));
      await mount();
      await go('/personal/habits');
      await waitFor(find.text('Reminder time: 09:15'));
      await tap(find.text('Next scheduled days'));
      expect(find.text('2026-12-04 · Fri'), findsOneWidget);
      final repository = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      ).read(personalHabitRepositoryProvider);
      final stale = saved;
      await reference.update({
        'notes': 'Remote note',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await expectLater(
        repository.update(
          PlanningDocument.fromFields(stale.metadata, DocumentKind.habit, {
            ...stale.fields,
            'title': 'Stale overwrite',
          }) as HabitDocument,
        ),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.conflict,
          ),
        ),
      );
      await tap(find.text('Refresh habits'));
      await waitFor(find.text('Remote note'));
      await waitFor(find.text('Edit habit'));
      await tap(find.text('Edit habit'));
      expect(
        tester.widget<TextFormField>(field('Notes')).controller!.text,
        'Remote note',
      );
      await tap(find.byType(DropdownButtonFormField<String>));
      await tap(find.text('Daily').last);
      await enter('Reminder time', '23:59');
      await tap(find.widgetWithText(FilledButton, 'Save habit'));
      await waitForSavedForm();
      await waitFor(find.text('Reminder time: 23:59'));
      saved = (await store.list(
        DocumentCodecs.habits,
        TaskMode.personal,
      )).single;
      expect(saved.weekdays, [1, 2, 3, 4, 5, 6, 7]);
      expect(saved.reminderMinute, 1439);
      await mount();
      await go('/personal/habits');
      await waitFor(find.text('Reminder time: 23:59'));
      await waitFor(find.text('Edit habit'));
      await tap(find.text('Edit habit'));
      await enter('Reminder time', '');
      await tap(find.widgetWithText(FilledButton, 'Save habit'));
      await waitForSavedForm();
      await waitFor(find.text('No reminder time'));
      saved = (await store.list(
        DocumentCodecs.habits,
        TaskMode.personal,
      )).single;
      expect(saved.reminderMinute, isNull);
      await go('/campus');
      expect(find.text('Read daily'), findsNothing);
      expect(find.text('Add habit'), findsNothing);
      await go('/personal/habits');
      await waitFor(find.text('Edit habit'));
      await tap(find.text('Edit habit'));
      await tap(find.text('Archive habit'));
      await tap(find.widgetWithText(FilledButton, 'Archive habit'));
      await waitFor(find.text('No habits yet. Add a habit to plan your week.'));
      expect(
        (await reference.get(const GetOptions(source: Source.server)))
            .data()!['archived'],
        true,
      );
      await mount();
      await go('/personal/habits');
      expect(find.text('Read daily'), findsNothing);
      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/habits');
      expect(find.text('Read daily'), findsNothing);
      await expectLater(
        reference.get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()),
      );
      await expectLater(
        repository.list(TaskMode.personal),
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
