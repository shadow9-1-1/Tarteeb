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
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/domain/course_form.dart';
import 'package:tarteeb/features/campus/domain/assignment_draft.dart';
import 'package:tarteeb/features/campus/presentation/assignment_editor_screen.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-C05 creates assignments in both views, survives reload and rejects foreign/archived course links',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('Assignment tests require local Firebase emulators.');
      }
      final clients = (await initializeFirebase(firebase))!;
      const password = 'Emulator-assignment-123!';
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
        final email = 'assignment-$name-$suffix@example.test';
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
            defaultModeSelected: true,
          ),
        );
        return store;
      }

      Future<void> waitFor(bool Function() ready) async {
        final limit = DateTime.now().add(const Duration(seconds: 30));
        while (!ready() && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          ready(),
          isTrue,
          reason: 'Assignment UI did not reach the expected state.',
        );
      }

      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(createApp(config, firebase: clients));
        await tester.pumpAndSettle();
        await waitFor(() => find.byType(HomeScreen).evaluate().isNotEmpty);
      }

      Future<void> go(String path) async {
        GoRouter.of(tester.element(find.byType(HomeScreen))).go(path);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await waitFor(() => finder.evaluate().isNotEmpty);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> fill(String title) async {
        final field = find.byKey(const ValueKey('assignment-title'));
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, title);
        final due = find.descendant(
          of: find.byKey(const ValueKey('assignment-due')),
          matching: find.byType(TextFormField),
        );
        await tester.ensureVisible(due);
        await tester.pumpAndSettle();
        await tester.enterText(due, '2027-01-01');
      }

      final bob = await account('bob');
      await bob.create(
        DocumentCodecs.courses,
        CourseDocument(
          metadata: DocumentMetadata(id: 'bob-only', ownerId: bob.ownerId),
          code: 'PRIVATE',
          title: 'Bob private course',
          term: 'Fall',
        ),
      );
      final store = await account('alice');
      final repositories = firestorePlanningRepositories(store);
      for (final (id, term) in [('course-a', 'Fall'), ('course-b', 'Spring')]) {
        await store.create(
          DocumentCodecs.courses,
          CourseDocument(
            metadata: DocumentMetadata(id: id, ownerId: store.ownerId),
            code: 'CS101',
            title: 'Computing',
            term: term,
          ),
        );
      }
      await mount();
      await go('/campus/courses/course-a');
      await tap(find.text('Add assignment'));
      await waitFor(
        () => find.text('CS101 · Computing (Fall)').evaluate().isNotEmpty,
      );
      await fill('Course assignment');
      await tap(find.byKey(const ValueKey('assignment-status')));
      await tap(find.text('In progress').last);
      await tap(find.byKey(const ValueKey('assignment-priority')));
      await tap(find.text('High').last);
      await tap(find.widgetWithText(FilledButton, 'Create assignment'));
      await waitFor(
        () => find.byType(AssignmentEditorScreen).evaluate().isEmpty,
      );
      final first = (await repositories.tasks.list(TaskMode.campus)).single;
      expect(first.courseId, 'course-a');
      expect(first.dueDate, '2027-01-01');
      expect(first.status, TaskStatus.inProgress);
      expect(first.priority, TaskPriority.high);
      expect(first.metadata.hasPendingTimestamps, isFalse);
      await waitFor(
        () => find
            .byKey(ValueKey('course-assignment-${first.metadata.id}'))
            .evaluate()
            .isNotEmpty,
      );
      await tap(find.text('Campus tasks'));
      await waitFor(() => find.text('Course assignment').evaluate().isNotEmpty);
      await tap(find.text('New assignment'));
      await waitFor(
        () =>
            find.byType(DropdownButtonFormField<String>).evaluate().isNotEmpty,
      );
      await tap(find.byType(DropdownButtonFormField<String>));
      expect(find.textContaining('Bob private'), findsNothing);
      await tap(find.text('CS101 · Computing (Spring)').last);
      await fill('Second assignment');
      await tap(find.widgetWithText(FilledButton, 'Create assignment'));
      await waitFor(
        () => find.byType(AssignmentEditorScreen).evaluate().isEmpty,
      );
      final tasks = await repositories.tasks.list(TaskMode.campus);
      expect(tasks, hasLength(2));
      expect(tasks.map((t) => t.metadata.id).toSet(), hasLength(2));
      expect(
        tasks.singleWhere((t) => t.title == 'Second assignment').courseId,
        'course-b',
      );

      await mount();
      await go('/campus/courses/course-a');
      await waitFor(() => find.text('Course assignment').evaluate().isNotEmpty);
      expect(find.text('Second assignment'), findsNothing);
      await go('/campus/tasks');
      await waitFor(() => find.text('Second assignment').evaluate().isNotEmpty);
      expect(find.text('Course assignment'), findsOneWidget);
      await go('/personal/tasks');
      expect(find.text('New assignment'), findsNothing);
      expect(find.text('Course assignment'), findsNothing);

      // Bypass the form to prove the persistence boundary rejects another owner's course ID.
      final foreign = TaskDocument(
        metadata: repositories.tasks.newMetadata(),
        mode: TaskMode.campus,
        title: 'Forbidden',
        dueDate: '2027-01-01',
        courseId: 'bob-only',
      );
      await expectLater(
        repositories.tasks.create(foreign),
        throwsA(isA<RepositoryFailure>()),
      );
      final raw = DocumentCodecs.tasks.toFirestore(foreign)
        ..['createdAt'] = FieldValue.serverTimestamp()
        ..['updatedAt'] = FieldValue.serverTimestamp();
      await expectLater(
        clients.firestore
            .doc('users/${store.ownerId}/tasks/${foreign.metadata.id}')
            .set(raw),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );

      // Archive after the picker loads, so creation must recheck inside its transaction.
      await go('/campus/courses/course-a/assignments/new');
      await waitFor(
        () => find.text('CS101 · Computing (Fall)').evaluate().isNotEmpty,
      );
      await fill('Stale assignment');
      final course = (await repositories.courses.fetch(
        'course-a',
        TaskMode.campus,
      ))!;
      await repositories.courses.update(archiveCourse(course));
      await tap(find.widgetWithText(FilledButton, 'Create assignment'));
      await waitFor(() => find.text('Refresh courses').evaluate().isNotEmpty);
      expect(find.text('Stale assignment'), findsOneWidget);
      expect(await repositories.tasks.list(TaskMode.campus), hasLength(2));
      await tap(find.text('Refresh courses'));
      await waitFor(
        () => find
            .textContaining('selected course is no longer available')
            .evaluate()
            .isNotEmpty,
      );
      expect(find.text('Stale assignment'), findsOneWidget);
      // Existing linked assignments remain editable after their course is archived.
      final saved = (await repositories.tasks.fetch(
        first.metadata.id,
        TaskMode.campus,
      ))!;
      await repositories.tasks.update(
        PlanningDocument.fromFields(saved.metadata, saved.kind, {
          ...saved.fields,
          'status': 'completed',
        }) as TaskDocument,
      );
      expect(
        (await repositories.tasks.fetch(
          first.metadata.id,
          TaskMode.campus,
        ))!.status,
        TaskStatus.completed,
      );
      expect(sameAssignment(first, saved), isTrue);
    },
  );
}
