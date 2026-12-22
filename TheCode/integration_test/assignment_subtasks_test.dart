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
import 'package:tarteeb/features/personal/presentation/personal_day_screen.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';

import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  // Advance frames explicitly while waiting for Firestore and branch changes.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  testWidgets(
    'FR-C16 assignment subtasks retain individual progress after reload',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('Subtask tests require local Firebase emulators.');
      }
      final clients = (await initializeFirebase(firebase))!;
      final account = await clients.auth.createUserWithEmailAndPassword(
        email: 'subtasks-${DateTime.now().microsecondsSinceEpoch}@example.test',
        password: 'Emulator-subtasks-123!',
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await account.user!.delete();
        await clients.auth.signOut();
      });
      final repos = firestorePlanningRepositories(
        OwnerDocumentStore(auth: clients.auth, firestore: clients.firestore),
      );
      final owner = repos.profile.ownerId;
      await repos.profile.create(
        UserDocument(
          metadata: DocumentMetadata(id: owner, ownerId: owner),
          timeZone: 'Africa/Cairo',
          displayName: 'Student',
          defaultModeSelected: true,
        ),
      );
      await repos.courses.create(
        CourseDocument(
          metadata: DocumentMetadata(id: 'alpha', ownerId: owner),
          code: 'CS402',
          title: 'Computing',
          term: 'Fall',
          credits: 0,
        ),
      );
      Future<void> waitFor(Finder finder) async {
        final limit = DateTime.now().add(const Duration(seconds: 45));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(finder, findsOneWidget);
      }

      Future<void> tap(Finder finder) async {
        await waitFor(finder);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        if (finder.hitTestable().evaluate().isEmpty) {
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
        }
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      GoRouter router() => GoRouter.of(tester.element(find.byType(HomeScreen)));
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          createApp(
            config,
            firebase: clients,
            dashboardClock: () => DateTime.utc(2027, 1, 1),
          ),
        );
        await waitFor(find.byType(HomeScreen));
        await tester.pumpAndSettle();
      }

      Future<void> enter(Finder finder, String text) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.enterText(finder, text);
        await tester.pumpAndSettle();
      }

      await mount();
      router().go('/campus/courses/alpha/assignments/new');
      await waitFor(find.text('CS402 · Computing (Fall)'));
      await enter(
        find.byKey(const ValueKey('assignment-title')),
        'Research report',
      );
      await enter(
        find.descendant(
          of: find.byKey(const ValueKey('assignment-due')),
          matching: find.byType(TextFormField),
        ),
        '2027-04-30',
      );
      for (final step in ['Outline', 'Review']) {
        await tap(find.text('Add subtask'));
        await enter(find.byType(TextFormField).last, step);
      }
      await tap(find.widgetWithText(FilledButton, 'Create assignment'));
      await waitFor(find.text('0 of 2 subtasks complete'));
      final first = (await repos.tasks.list(TaskMode.campus)).single;
      final path = '/campus/tasks/${first.metadata.id}';
      expect(first.courseId, 'alpha');
      expect(first.checklist.items.map((i) => i.title), ['Outline', 'Review']);
      router().go(path);
      await waitFor(find.text('Subtasks'));
      await tap(find.text('Review'));
      await waitFor(find.text('1 of 2 subtasks complete'));
      final saved = (await repos.tasks.fetch(
        first.metadata.id,
        TaskMode.campus,
      ))!;
      expect(saved.status, TaskStatus.toDo);
      expect(saved.completedAt, isNull);
      expect(saved.checklist.items.first.isCompleted, isFalse);
      expect(saved.checklist.items.last.isCompleted, isTrue);
      expect(saved.checklist.items.last.id, first.checklist.items.last.id);
      await tap(find.text('Personal'));
      await waitFor(find.byType(PersonalDayScreen));
      expect(find.text('Subtasks'), findsNothing);
      await tap(find.text('Campus'));
      await waitFor(find.text('1 of 2 subtasks complete'));
      await mount();
      router().go(path);
      await waitFor(find.text('Subtasks'));
      await waitFor(find.text('1 of 2 subtasks complete'));
      await tap(find.text('Review'));
      await waitFor(find.text('0 of 2 subtasks complete'));
      expect(
        (await repos.tasks.fetch(
          first.metadata.id,
          TaskMode.campus,
        ))!.checklist.sameItems(first.checklist.items),
        isTrue,
      );
    },
  );
}
