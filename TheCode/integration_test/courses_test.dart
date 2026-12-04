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
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/domain/course_form.dart';
import 'package:tarteeb/features/campus/presentation/course_management.dart';
import 'package:tarteeb/features/campus/presentation/course_detail_screen.dart';
import 'package:tarteeb/features/shared/dashboard/presentation/mode_dashboard_screen.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'FR-C01 create, reopen, edit and archive preserve owner and linked IDs',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError(
          'Course tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(firebase))!;
      const password = 'Emulator-courses-123!';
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
        final email = 'courses-$name-$suffix@example.test';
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
        final limit = DateTime.now().add(const Duration(seconds: 25));
        while (!ready() && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(ready(), isTrue, reason: 'UI did not reach the expected state.');
      }

      Future<void> tap(String text) async {
        await waitFor(() => find.text(text).evaluate().isNotEmpty);
        final finder = find.text(text).last;
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> enter(String name, String value) async {
        final finder = find.byKey(ValueKey('course-$name'));
        await tester.ensureVisible(finder);
        await tester.enterText(finder, value);
      }

      Future<void> go(String path) async {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
        await tester.pumpAndSettle();
      }

      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(createApp(config, firebase: clients));
        await tester.pumpAndSettle();
        await waitFor(
          () =>
              find.byType(ModeDashboardScreen).evaluate().isNotEmpty ||
              find.byType(CourseDetailScreen).evaluate().isNotEmpty,
        );
      }

      final store = await account('alice');
      final repositories = firestorePlanningRepositories(store);
      await mount();
      await go('/campus/courses');
      await tap('Add course');
      for (final (field, value) in [
        ('code', 'CS101'),
        ('title', 'Computing'),
        ('term', 'Fall 2026'),
        ('instructor', 'Dr. Ali'),
        ('color', '#123ABC'),
      ]) {
        await enter(field, value);
      }
      await tap('Save course');
      await waitFor(() => find.byType(CourseDialog).evaluate().isEmpty);
      final original = (await repositories.courses.list(TaskMode.campus))
          .single;
      final id = original.metadata.id;
      expect(id, isNotEmpty);
      expect(original.metadata.hasPendingTimestamps, isFalse);
      expect(original.credits, isNull);
      expect(original.color, '#123ABC');
      expect(original.metadata.ownerId, store.ownerId);

      final otherId = repositories.courses.newMetadata();
      expect(otherId.id, isNot(id));
      await repositories.courses.create(
        CourseDocument(
          metadata: otherId,
          code: 'CS101',
          title: 'Next term',
          term: 'Spring 2027',
        ),
      );
      // Identical codes are legitimate across terms; identity never uses the code.
      await repositories.tasks.create(
        TaskDocument(
          metadata: store.newMetadata(),
          mode: TaskMode.campus,
          title: 'Course assignment',
          courseId: id,
        ),
      );
      await repositories.meetings.create(
        MeetingDocument(
          metadata: store.newMetadata(),
          courseId: id,
          title: 'Lecture',
          meetingKind: MeetingKind.lecture,
          weekday: 1,
          startMinute: 540,
          endMinute: 600,
          timeZone: 'Africa/Cairo',
          validFrom: '2026-09-01',
          validUntil: '2027-01-01',
        ),
      );
      final beforeTask = (await repositories.tasks.list(TaskMode.campus))
          .single;
      final beforeMeeting = (await repositories.meetings.list(TaskMode.campus))
          .single;

      await mount();
      await go('/campus/courses/$id');
      await tap('Edit course');
      expect(find.text('Computing'), findsWidgets);
      await enter('code', 'CS102');
      await enter('title', 'Advanced computing');
      await enter('credits', '3.5');
      await tap('Save course');
      await waitFor(() => find.byType(CourseDialog).evaluate().isEmpty);
      final edited = (await repositories.courses.fetch(id, TaskMode.campus))!;
      expect(edited.metadata.id, id);
      expect(edited.metadata.createdAt, original.metadata.createdAt);
      expect(edited.code, 'CS102');
      expect(edited.credits, 3.5);
      // A stale editor/archive must not overwrite newer course fields.
      await expectLater(
        repositories.courses.update(archiveCourse(original)),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.conflict,
          ),
        ),
      );

      await tap('Archive course');
      await waitFor(
        () => find
            .textContaining('1 assignments/tasks, 1 meetings')
            .evaluate()
            .isNotEmpty,
      );
      await tap('Cancel');
      expect(
        (await repositories.courses.fetch(id, TaskMode.campus))!.archived,
        isFalse,
      );
      await tap('Archive course');
      await waitFor(
        () => find
            .textContaining('1 assignments/tasks, 1 meetings')
            .evaluate()
            .isNotEmpty,
      );
      await tap('Archive');
      await waitFor(() => find.byType(CourseDialog).evaluate().isEmpty);
      final archived = (await repositories.courses.fetch(id, TaskMode.campus))!;
      expect(archived.archived, isTrue);
      expect(archived.code, 'CS102');
      expect(
        (await repositories.tasks.fetch(
          beforeTask.metadata.id,
          TaskMode.campus,
        ))!.fields,
        beforeTask.fields,
      );
      expect(
        (await repositories.meetings.fetch(
          beforeMeeting.metadata.id,
          TaskMode.campus,
        ))!.fields,
        beforeMeeting.fields,
      );
      expect(
        (await repositories.courses.list(TaskMode.campus))
            .map((c) => c.metadata.id),
        [otherId.id],
      );
      expect(await repositories.courses.list(TaskMode.personal), isEmpty);

      await mount();
      await go('/campus/courses/$id');
      await waitFor(
        () => find.textContaining('Course archived.').evaluate().isNotEmpty,
      );
      expect(find.text('Edit course'), findsNothing);
      await go('/personal');
      expect(find.byType(CourseManagement), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final bob = await account('bob');
      expect(
        await firestorePlanningRepositories(bob).courses.list(TaskMode.campus),
        isEmpty,
      );
      await expectLater(
        clients.firestore
            .doc('users/${store.ownerId}/courses/$id')
            .get(const GetOptions(source: Source.server)),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
    },
  );
}
