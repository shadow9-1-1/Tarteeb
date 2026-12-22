import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/features/personal/data/firebase_habit_completion_repository.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/app/home_screen.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/summary/domain/productivity_summary.dart';
import 'package:tarteeb/features/shared/summary/presentation/summary_screen.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P14 Personal summaries combine saved records, reload and isolate users',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('Summary tests require local Firebase emulators.');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final clients = (await initializeFirebase(firebase))!;
      const password = 'Emulator-summary-123!';
      final suffix = DateTime.now().microsecondsSinceEpoch;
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
      Future<OwnerDocumentStore> account(String name) async {
        await clients.auth.signOut();
        final email = 'performance-$name-$suffix@example.test';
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

      Future<void> waitFor(bool Function() ready) async {
        final deadline = DateTime.now().add(const Duration(seconds: 30));
        while (!ready() && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          ready(),
          isTrue,
          reason: 'Summary did not reach its expected state.',
        );
      }

      GoRouter router() => GoRouter.of(tester.element(find.byType(HomeScreen)));
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(createApp(config, firebase: clients));
        await tester.pumpAndSettle();
        await waitFor(() => find.byType(HomeScreen).evaluate().isNotEmpty);
      }

      Future<void> go(String location) async {
        router().go(location);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Refresh summary'));
        await tester.pumpAndSettle();
      }

      Future<void> totals(int tasks, String duration) async {
        bool ready() {
          final metrics = tester.widgetList<SummaryMetric>(
            find.byType(SummaryMetric),
          );
          return metrics.any(
                (m) => m.label == 'Completed tasks' && m.value == '$tasks',
              ) &&
              metrics.any(
                (m) => m.label == 'Recorded focus time' && m.value == duration,
              );
        }

        await tester.ensureVisible(find.text('Refresh summary'));
        await tester.pumpAndSettle();
        await waitFor(ready);
      }

      Future<void> refresh() async {
        await tester.scrollUntilVisible(
          find.text('Refresh summary'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Refresh summary'));
        await tester.pumpAndSettle();
      }

      final store = await account('alice').timeout(const Duration(seconds: 60));
      final now = DateTime.now().toUtc();
      final range = SummaryRange.lastSevenDays(now, 'UTC');
      final yesterday = SummaryRange.dateKey(
        now.subtract(const Duration(days: 1)),
      );
      final owner = store.ownerId;
      DocumentMetadata meta(String id) =>
          DocumentMetadata(id: id, ownerId: owner);
      for (final mode in TaskMode.values) {
        await store.create(
          DocumentCodecs.tasks,
          TaskDocument(
            metadata: meta(mode.name),
            title: '${mode.name} task',
            mode: mode,
            status: TaskStatus.completed,
          ),
        );
        await store.create(
          DocumentCodecs.focus,
          FocusDocument(
            metadata: meta(mode.name),
            mode: mode,
            startedAt: now.subtract(const Duration(minutes: 12)),
            endedAt: now,
            durationSeconds: mode == TaskMode.personal ? 305 : 77,
          ),
        );
      }
      await store.create(
        DocumentCodecs.habits,
        HabitDocument(
          metadata: meta('walk'),
          title: 'Evening walk',
          startDate: yesterday,
          weekdays: const [1, 2, 3, 4, 5, 6, 7],
          timeZone: 'UTC',
        ),
      );
      final habit = (await store.read(DocumentCodecs.habits, 'walk'))!;
      final logs = FirebaseHabitCompletionRepository(
        auth: clients.auth,
        firestore: clients.firestore,
        ownerId: owner,
        sessionIsCurrent: () => clients.auth.currentUser?.uid == owner,
      );
      await logs.setCompleted(habit, yesterday, true, now: now);
      debugPrint('FR-P14 opening the dashboard report');
      await mount();
      router().go('/personal');
      await tester.pumpAndSettle();
      await waitFor(() => find.text('View summary').evaluate().isNotEmpty);
      await tester.ensureVisible(find.text('View summary'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View summary'));
      await tester.pumpAndSettle();
      Future<void> checkHabits(String label) async {
        await waitFor(
          () => find.text('Habit performance').evaluate().isNotEmpty,
        );
        await tester.ensureVisible(find.text('Habit performance'));
        await tester.pumpAndSettle();
        await waitFor(() => find.text(label).evaluate().isNotEmpty);
      }

      await totals(1, '0h 5m 5s');
      await checkHabits('1 of 2 check-ins');
      debugPrint('FR-P14 refreshing persisted check-ins');
      await logs.setCompleted(habit, range.until, true, now: now);
      await refresh();
      await checkHabits('2 of 2 check-ins');
      await mount();
      await go(range.location(TaskMode.personal));
      await totals(1, '0h 5m 5s');
      await checkHabits('2 of 2 check-ins');
      await go(range.location(TaskMode.campus));
      await totals(1, '0h 1m 17s');
      expect(find.text('Habit performance'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      debugPrint('FR-P14 verifying account isolation');
      await account('bob');
      await mount();
      await go(range.location(TaskMode.personal));
      await totals(0, '0h 0m 0s');
      await checkHabits('No active habits yet.');
      expect(find.text('Evening walk'), findsNothing);
    },
  );
}
