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
import 'package:tarteeb/features/shared/dashboard/presentation/mode_dashboard_screen.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S07/S08/S10/S11 persisted task lifecycle, counts and owner isolation',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Dashboard tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      final now = DateTime.utc(2026, 12, 1, 12);
      const password = 'Emulator-dashboard-123!';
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
      await clients.auth.signOut();
      Future<OwnerDocumentStore> account(String name) async {
        final email = 'dashboard-$name-$suffix@example.test';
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
            defaultModeSelected: true,
          ),
        );
        return store;
      }

      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          createApp(appConfig, firebase: clients, dashboardClock: () => now),
        );
        await tester.pumpAndSettle();
      }

      GoRouter router() =>
          GoRouter.of(tester.element(find.byType(Scaffold).first));
      Future<void> go(String path) async {
        router().go(path);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await tester.pumpAndSettle();
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      int count(String label) => tester
          .widgetList<DashboardCountCard>(find.byType(DashboardCountCard))
          .firstWhere((c) => c.label == label)
          .count;
      final store = await account('alice');
      final owner = store.ownerId;
      DocumentMetadata meta(String id) =>
          DocumentMetadata(id: id, ownerId: owner);
      await store.create(
        DocumentCodecs.courses,
        CourseDocument(
          metadata: meta('CourseABC'),
          code: 'SWAPD402',
          title: 'App development',
          term: 'Fall',
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('TaskABC'),
          mode: TaskMode.campus,
          title: 'Campus private deadline',
          dueAt: now.add(const Duration(hours: 1)),
          courseId: 'CourseABC',
          tags: ['project'],
          estimatedMinutes: 45,
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('overdue'),
          mode: TaskMode.campus,
          title: 'Overdue work',
          dueAt: now.subtract(const Duration(hours: 1)),
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('done'),
          mode: TaskMode.campus,
          title: 'Completed hidden deadline',
          status: TaskStatus.completed,
          dueAt: now,
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('archived'),
          mode: TaskMode.campus,
          title: 'Archived hidden deadline',
          archived: true,
          dueAt: now,
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('PersonalABC'),
          mode: TaskMode.personal,
          title: 'Personal private deadline',
          dueDate: '2026-12-01',
        ),
      );
      await store.create(
        DocumentCodecs.meetings,
        MeetingDocument(
          metadata: meta('MeetingABC'),
          courseId: 'CourseABC',
          title: 'Afternoon lab',
          meetingKind: MeetingKind.lab,
          weekday: 2,
          startMinute: 840,
          endMinute: 900,
          timeZone: 'UTC',
          validFrom: '2026-12-01',
          validUntil: '2026-12-31',
        ),
      );
      await store.create(
        DocumentCodecs.habits,
        HabitDocument(
          metadata: meta('HabitABC'),
          title: 'Evening reading',
          weekdays: [2],
          reminderMinute: 1080,
          timeZone: 'UTC',
          startDate: '2026-12-01',
        ),
      );
      await store.create(
        DocumentCodecs.focus,
        FocusDocument(
          metadata: meta('FocusABC'),
          mode: TaskMode.personal,
          startedAt: now.subtract(const Duration(minutes: 25)),
          endedAt: now,
          durationSeconds: 1500,
        ),
      );
      await store.create(
        DocumentCodecs.calendar,
        CalendarDocument(
          metadata: meta('EventABC'),
          mode: TaskMode.personal,
          title: 'Personal calendar event',
          startsAt: now.add(const Duration(hours: 3)),
          endsAt: now.add(const Duration(hours: 4)),
          timeZone: 'UTC',
        ),
      );
      await mount();
      expect(find.text('Your campus day'), findsOneWidget);
      expect(
        find.byType(DashboardCountCard),
        findsNWidgets(6),
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data)
            .join('\n'),
      );
      expect(
        (
          count('Open tasks'),
          count('Completed tasks'),
          count('Due today'),
          count('Overdue tasks'),
        ),
        (2, 1, 2, 1),
      );
      expect(
        (count('Active courses'), count('Classes in next 7 days')),
        (1, 1),
      );
      expect(find.text('Campus private deadline'), findsOneWidget);
      expect(find.text('Personal private deadline'), findsNothing);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ModeDashboardScreen).first),
      );
      final oldTasks = container.read(taskRepositoryProvider);
      final oldTask = (await oldTasks.fetchTasks(TaskMode.campus))
          .firstWhere((t) => t.id == 'TaskABC');
      // Complete a late task from the list, then reopen after app recreation.
      await go('/campus/tasks');
      expect(find.text('Overdue'), findsOneWidget);
      await tap(
        find.descendant(
          of: find.byKey(const ValueKey('overdue')),
          matching: find.byType(Checkbox),
        ),
      );
      await go('/campus');
      expect(
        (count('Open tasks'), count('Completed tasks'), count('Overdue tasks')),
        (1, 2, 0),
      );
      await mount();
      await go('/campus');
      expect(
        (count('Open tasks'), count('Completed tasks'), count('Overdue tasks')),
        (1, 2, 0),
      );
      await go('/campus/tasks/overdue');
      await tap(find.widgetWithText(OutlinedButton, 'Reopen task'));
      expect(find.text('Overdue'), findsOneWidget);
      final reopened =
          (await clients.firestore
                  .doc('users/$owner/tasks/overdue')
                  .get(const GetOptions(source: Source.server)))
              .data()!;
      expect(reopened['status'], 'toDo');
      expect(
        (reopened['dueAt'] as Timestamp).toDate().toUtc(),
        now.subtract(const Duration(hours: 1)),
      );
      expect(reopened.containsKey('overdue'), isFalse);
      await mount();
      await go('/campus');
      expect(
        (count('Open tasks'), count('Completed tasks'), count('Overdue tasks')),
        (2, 1, 1),
      );
      for (final invalid in [
        const Task(id: 'TaskABC', mode: TaskMode.personal, title: 'Wrong mode'),
        const Task(
          id: 'archived',
          mode: TaskMode.campus,
          title: 'Archived task',
        ),
      ]) {
        await expectLater(
          oldTasks.setTaskStatus(
            id: invalid.id,
            mode: invalid.mode,
            status: TaskStatus.completed,
          ),
          throwsA(
            isA<RepositoryFailure>().having(
              (e) => e.kind,
              'kind',
              FailureKind.notFound,
            ),
          ),
        );
        await expectLater(
          oldTasks.updateTask(invalid),
          throwsA(
            isA<RepositoryFailure>().having(
              (e) => e.kind,
              'kind',
              FailureKind.notFound,
            ),
          ),
        );
        await expectLater(
          oldTasks.deleteTask(invalid),
          throwsA(
            isA<RepositoryFailure>().having(
              (e) => e.kind,
              'kind',
              FailureKind.notFound,
            ),
          ),
        );
      }
      await tap(find.text('Campus private deadline'));
      expect(
        router().routeInformationProvider.value.uri.path,
        '/campus/tasks/TaskABC',
      );
      // The loaded UI snapshot must not overwrite a newer edit on the server.
      await clients.firestore.doc('users/$owner/tasks/TaskABC').update({
        'notes': 'Edited on another device',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await tap(find.widgetWithText(OutlinedButton, 'Mark complete'));
      final saved =
          (await clients.firestore
                  .doc('users/$owner/tasks/TaskABC')
                  .get(const GetOptions(source: Source.server)))
              .data()!;
      expect(saved['status'], 'completed');
      expect(saved['notes'], 'Edited on another device');
      expect(saved['courseId'], 'CourseABC');
      expect(saved['tags'], ['project']);
      expect(saved['estimatedMinutes'], 45);
      expect(
        (saved['dueAt'] as Timestamp).toDate().toUtc(),
        now.add(const Duration(hours: 1)),
      );
      await go('/campus');
      expect((count('Open tasks'), count('Completed tasks')), (1, 2));
      expect(find.text('Campus private deadline'), findsNothing);
      await tap(find.widgetWithText(NavigationDestination, 'Personal'));
      expect(
        (
          count('Open tasks'),
          count('Habits scheduled today'),
          count('Focus minutes today'),
        ),
        (1, 1, 25),
      );
      expect(find.text('Personal calendar event'), findsOneWidget);
      expect(find.text('Afternoon lab'), findsNothing);
      await go('/personal/tasks/new');
      await tap(find.widgetWithText(FilledButton, 'Create task'));
      expect(find.text('Enter a task title.'), findsOneWidget);
      expect(await oldTasks.fetchTasks(TaskMode.personal), hasLength(1));
      await tester.enterText(
        find.byType(TextFormField).first,
        'Durable personal task',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '2026-12-02');
      await tester.enterText(find.byType(TextFormField).at(2), '2026-12-01');
      await tester.enterText(find.byType(TextFormField).at(3), '10:00');
      await tester.enterText(find.byType(TextFormField).at(4), '2026-12-01');
      await tester.enterText(find.byType(TextFormField).at(5), '09:00');
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await tap(find.widgetWithText(FilledButton, 'Create task'));
      expect(find.text('End must be later than start.'), findsOneWidget);
      expect(await oldTasks.fetchTasks(TaskMode.personal), hasLength(1));
      await tester.enterText(find.byType(TextFormField).at(5), '11:00');
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await tap(find.widgetWithText(FilledButton, 'Create task'));
      await go('/personal');
      expect(count('Open tasks'), 2);
      await mount(); // destroys providers and router; uses server state and restored mode
      expect(find.text('Your personal day'), findsOneWidget);
      expect(count('Open tasks'), 2);
      await go('/personal/tasks');
      expect(find.text('Durable personal task'), findsOneWidget);
      expect(find.text('Due 2026-12-02'), findsOneWidget);
      final durable = (await oldTasks.fetchTasks(TaskMode.personal))
          .firstWhere((task) => task.title == 'Durable personal task');
      expect(durable.startsAt, DateTime(2026, 12, 1, 10).toUtc());
      expect(durable.endsAt, DateTime(2026, 12, 1, 11).toUtc());
      for (final invalid in [
        durable.copyWith(title: '   '),
        durable.copyWith(endsAt: durable.startsAt),
      ]) {
        await expectLater(
          oldTasks.updateTask(invalid),
          throwsA(
            isA<RepositoryFailure>().having(
              (e) => e.kind,
              'kind',
              FailureKind.invalidData,
            ),
          ),
        );
      }
      await tap(find.text('Durable personal task'));
      await tap(find.widgetWithText(FilledButton, 'Edit task'));
      await tester.enterText(
        find.byType(TextFormField).first,
        'Edited durable task',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '2024-02-29');
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(ChoiceChip, 'High'));
      await tap(find.widgetWithText(ChoiceChip, 'In progress'));
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await tap(find.widgetWithText(FilledButton, 'Save changes'));
      expect(find.text('Due 2024-02-29'), findsOneWidget);
      final durableReference = clients.firestore.doc(
        'users/$owner/tasks/${durable.id}',
      );
      final edited = (await durableReference.get(
        const GetOptions(source: Source.server),
      )).data()!;
      expect(edited['title'], 'Edited durable task');
      expect(edited['priority'], 'high');
      expect(edited['status'], 'inProgress');
      expect(edited['dueDate'], '2024-02-29');
      expect(
        (edited['startsAt'] as Timestamp).toDate().toUtc(),
        durable.startsAt,
      );
      expect((edited['endsAt'] as Timestamp).toDate().toUtc(), durable.endsAt);
      expect(find.text('Overdue'), findsOneWidget);
      await tap(find.widgetWithText(OutlinedButton, 'Mark complete'));
      expect(find.text('Overdue'), findsNothing);
      await go('/personal');
      expect(
        (count('Open tasks'), count('Completed tasks'), count('Overdue tasks')),
        (1, 1, 0),
      );
      await go('/personal/tasks/${durable.id}');
      await tap(find.widgetWithText(OutlinedButton, 'Reopen task'));
      expect(find.text('Overdue'), findsOneWidget);
      await go('/personal');
      expect(
        (count('Open tasks'), count('Completed tasks'), count('Overdue tasks')),
        (2, 0, 1),
      );
      await go('/personal/tasks/${durable.id}');
      await tap(find.widgetWithText(TextButton, 'Delete task'));
      await tap(find.widgetWithText(FilledButton, 'Delete task'));
      expect(find.text('Edited durable task'), findsNothing);
      expect(
        (await durableReference.get(const GetOptions(source: Source.server)))
            .data()!['archived'],
        isTrue,
      );
      await expectLater(
        oldTasks.updateTask(durable),
        throwsA(isA<RepositoryFailure>()),
      );
      await mount();
      await go('/personal/tasks/${durable.id}');
      expect(find.text('Task not found'), findsOneWidget);
      await go('/personal');
      expect(count('Open tasks'), 1);
      await go('/personal/tasks/TaskABC');
      expect(find.text('Task not found'), findsOneWidget);
      await go('/campus');
      expect((count('Open tasks'), count('Completed tasks')), (1, 2));
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardCountCard), findsNothing);
      await account('bob');
      await mount();
      expect(count('Open tasks'), 0);
      expect(find.text('Afternoon lab'), findsNothing);
      await expectLater(
        oldTasks.setTaskStatus(
          id: oldTask.id,
          mode: oldTask.mode,
          status: TaskStatus.toDo,
        ),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.unauthenticated,
          ),
        ),
      );
      await expectLater(
        clients.firestore.doc('users/$owner/tasks/TaskABC').update({
          'status': 'toDo',
          'updatedAt': FieldValue.serverTimestamp(),
        }),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
      await expectLater(
        oldTasks.updateTask(oldTask),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.unauthenticated,
          ),
        ),
      );
      await expectLater(
        oldTasks.deleteTask(oldTask),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.unauthenticated,
          ),
        ),
      );
      await expectLater(
        clients.firestore.doc('users/$owner/tasks/TaskABC').update({
          'archived': true,
          'updatedAt': FieldValue.serverTimestamp(),
        }),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
      await expectLater(
        clients.firestore
            .doc('users/$owner/tasks/TaskABC')
            .get(const GetOptions(source: Source.server)),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
      await go('/campus/tasks/TaskABC');
      expect(find.text('Task not found'), findsOneWidget);
    },
  );
}
