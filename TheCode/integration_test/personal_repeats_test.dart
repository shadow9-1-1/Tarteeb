import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/core/widgets/app_button.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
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
    'FR-P12 repeat a Personal task and habit across midnight without duplicates',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError('Repeat tests require Firebase emulators.');
      }
      // Settle the first device frame before starting native Firebase calls.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final clients = (await initializeFirebase(config))!;
      var now = DateTime.utc(2026, 12, 4, 21, 30);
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
        final email = 'personal-repeats-$name-$suffix@example.test';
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

      final store = await account('alice').timeout(const Duration(seconds: 60));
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

      debugPrint('FR-P12 creating a repeating task');
      await mount();
      await go('/personal/tasks/new');
      await waitFor(find.text('Repeat'));
      await tester.enterText(find.byType(TextFormField).first, 'Daily review');
      await tester.enterText(find.byType(TextFormField).at(1), '2026-12-04');
      await tap(find.widgetWithText(ChoiceChip, 'Daily'));
      await tap(find.widgetWithText(AppButton, 'Create task'));
      await waitFor(find.text('Due 2026-12-04 · Daily'));
      final id = (await store.list(
        DocumentCodecs.tasks,
        TaskMode.personal,
      )).single.metadata.id;
      await go('/personal/tasks/$id');
      await tap(find.text('Mark complete'));
      await waitFor(find.text('Reopen task'));

      debugPrint('FR-P12 creating a weekly habit');
      await go('/personal/habits');
      await tap(find.text('Add habit'));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Habit title'),
        'Friday walk',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Reminder time'),
        '09:00',
      );
      await tap(find.byType(DropdownButtonFormField<String>));
      await tap(find.text('Weekly').last);
      await tap(find.widgetWithText(FilterChip, 'Fri'));
      await tap(find.widgetWithText(FilledButton, 'Create habit'));
      await waitFor(find.text('Weekly · Fri'));

      // The next day in Cairo still has the same UTC date.
      debugPrint('FR-P12 checking the next profile day');
      now = DateTime.utc(2026, 12, 4, 22, 30);
      await mount();
      await go('/personal/tasks/$id');
      await waitFor(find.text('Due 2026-12-05 · Daily'));
      await tap(find.text('Mark complete'));
      await waitFor(find.text('Reopen task'));
      await mount();
      await go('/personal/tasks/$id');
      await waitFor(find.text('Reopen task'));
      final tasks = await store.list(DocumentCodecs.tasks, TaskMode.personal);
      final habits = await store.list(DocumentCodecs.habits, TaskMode.personal);
      expect(tasks.single.repeat!.frequency, RepeatFrequency.daily);
      expect(tasks.single.repeat!.completed, {'2026-12-04', '2026-12-05'});
      expect(habits.single.weekdays, [DateTime.friday]);
      final records = PlanningRecords(
        ownerId: store.ownerId,
        timeZone: 'Africa/Cairo',
        tasks: tasks,
        habits: habits,
      );
      for (var load = 0; load < 2; load++) {
        final page = CalendarCalculator.compute(
          records,
          TaskMode.personal,
          CalendarSelection(DateTime.utc(2026, 12)),
        );
        final entries = page.days.expand((d) => d.entries).toList();
        expect(
          entries.where((e) => e.kind == CalendarEntryKind.task),
          hasLength(26),
        );
        expect(
          entries.where((e) => e.kind == CalendarEntryKind.habit),
          hasLength(4),
        );
        expect(
          entries.map((e) => e.identity).toSet(),
          hasLength(entries.length),
        );
      }
      await clients.auth.signOut();
      final other = await account('bob');
      expect(
        await other.list(DocumentCodecs.tasks, TaskMode.personal),
        isEmpty,
      );
      await expectLater(
        clients.firestore
            .doc('users/${store.ownerId}/tasks/$id')
            .get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()),
      );
    },
  );
}
