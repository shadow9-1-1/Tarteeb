import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/features/campus/presentation/course_detail_screen.dart';
import 'package:tarteeb/features/shared/dashboard/presentation/mode_dashboard_screen.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';

import '../test/support/course_details.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-C02 linked assignments/events survive navigation and reload without crossing owner or mode',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError(
          'Course detail tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(firebase))!;
      const password = 'Emulator-course-detail-123!';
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
        final email = 'course-details-$name-$suffix@example.test';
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
          reason: 'Course UI did not reach the expected state.',
        );
      }

      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          createApp(config, firebase: clients, dashboardClock: () => courseNow),
        );
        await tester.pumpAndSettle();
        await waitFor(
          () =>
              find.byType(ModeDashboardScreen).evaluate().isNotEmpty ||
              find.byType(CourseDetailScreen).evaluate().isNotEmpty,
        );
      }

      GoRouter router() =>
          GoRouter.of(tester.element(find.byType(Scaffold).first));
      Future<void> go(String path) async {
        router().go(path);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await waitFor(() => finder.evaluate().isNotEmpty);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> checkDetails() async {
        await waitFor(() => find.text('Assignments').evaluate().isNotEmpty);
        expect(find.text('CS101 · Computing'), findsOneWidget);
        for (final title in [
          'completed',
          'overdue',
          'future',
          'unscheduled',
          'lecture-override',
          'course-event',
          'assignment-event',
        ]) {
          expect(find.text(title), findsOneWidget);
        }
        for (final title in [
          'personal',
          'other',
          'standalone',
          'other-event',
          'unlinked-event',
          'expired-event',
          'later-event',
        ]) {
          expect(find.text(title), findsNothing);
        }
        expect(find.text('Due 2026-12-04 · All day'), findsOneWidget);
      }

      final store = await account('alice');
      final fixture = courseDetailsFixture(owner: store.ownerId);
      for (final course in fixture.courses) {
        await store.create(DocumentCodecs.courses, course);
      }
      for (final task in fixture.tasks) {
        await store.create(DocumentCodecs.tasks, task);
      }
      for (final meeting in fixture.meetings) {
        await store.create(DocumentCodecs.meetings, meeting);
      }
      for (final event in fixture.calendar) {
        await store.create(DocumentCodecs.calendar, event);
      }
      await mount();
      await go('/campus/courses');
      await waitFor(() => find.text('CS101 · Computing').evaluate().isNotEmpty);
      await tap(find.text('CS101 · Computing'));
      await checkDetails();

      await tap(find.byKey(const ValueKey('course-assignment-unscheduled')));
      await waitFor(() => find.text('Mark complete').evaluate().isNotEmpty);
      await tap(find.text('Mark complete'));
      await waitFor(() => find.text('Reopen task').evaluate().isNotEmpty);
      expect(
        (await store.read(DocumentCodecs.tasks, 'unscheduled'))!.status,
        TaskStatus.completed,
      );
      router().pop();
      await tester.pumpAndSettle();
      await checkDetails();
      final assignment = find.byKey(
        const ValueKey('course-assignment-unscheduled'),
      );
      expect(
        find.descendant(
          of: assignment,
          matching: find.text('Completed · Normal priority'),
        ),
        findsOneWidget,
      );
      await mount();
      await go('/campus/courses/course-a');
      await checkDetails();
      expect(
        find.descendant(
          of: assignment,
          matching: find.text('Completed · Normal priority'),
        ),
        findsOneWidget,
      );

      await go('/campus/courses/course-b');
      await waitFor(
        () => find.text('CS101 · Other term').evaluate().isNotEmpty,
      );
      expect(find.text('unscheduled'), findsNothing);
      await go('/personal');
      expect(find.byType(CourseDetailScreen), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await account('bob');
      await mount();
      await go('/campus/courses/course-a');
      await waitFor(() => find.text('Course not found').evaluate().isNotEmpty);
      expect(find.text('Assignments'), findsNothing);
      expect(find.text('Computing'), findsNothing);
    },
  );
}
