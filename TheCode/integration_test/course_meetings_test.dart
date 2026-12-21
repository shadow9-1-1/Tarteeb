import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/presentation/course_detail_screen.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../test/support/course_details.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'FR-C03 weekly series survives a fresh course screen, edits and archive',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('Meeting tests require local Firebase emulators.');
      }
      final clients = (await initializeFirebase(firebase))!;
      final account = await clients.auth.createUserWithEmailAndPassword(
        email: 'meetings-${DateTime.now().microsecondsSinceEpoch}@example.test',
        password: 'Emulator-meetings-123!',
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await account.user!.delete();
        await clients.auth.signOut();
      });
      final store = OwnerDocumentStore(
        auth: clients.auth,
        firestore: clients.firestore,
      );
      final repos = firestorePlanningRepositories(store);
      final fixture = courseDetailsFixture(owner: store.ownerId);
      await repos.profile.create(
        UserDocument(
          metadata: repos.profile.newMetadata(),
          displayName: 'Student',
          timeZone: fixture.timeZone,
        ),
      );
      for (final course in fixture.courses) {
        await repos.courses.create(course);
      }
      await repos.meetings.create(fixture.meetings.last);

      Future<void> waitFor(String text) async {
        final limit = DateTime.now().add(const Duration(seconds: 30));
        while (find.text(text).evaluate().isEmpty &&
            DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text(text), findsOneWidget);
      }

      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              planningRepositoriesProvider.overrideWithValue(
                firestorePlanningRepositories(store),
              ),
              appClockProvider.overrideWithValue(() => courseNow),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: CustomScrollView(
                  slivers: [CourseDetailScreen(courseId: 'course-a')],
                ),
              ),
            ),
          ),
        );
        await waitFor('Add meeting');
        await tester.pumpAndSettle();
      }

      Future<void> tap(String text) async {
        final finder = find.text(text).last;
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> enter(String field, String value) async {
        final finder = find.byKey(ValueKey('meeting-$field'));
        await tester.ensureVisible(finder);
        await tester.enterText(finder, value);
        await tester.pumpAndSettle();
      }

      await mount();
      await tap('Add meeting');
      await tap('Lab');
      await tap('Sun');
      await enter('start', '09:15');
      await enter('end', '10:30');
      await enter('until', '2026-12-31');
      await enter('room', 'B12');
      await tap('Save meeting');
      await waitFor('Sunday · 09:15–10:30');
      await mount();
      expect(find.text('Lab · B12'), findsOneWidget);
      final saved = (await repos.meetings.forCourse('course-a')).single;
      expect(saved.courseId, 'course-a');
      expect(saved.metadata.ownerId, store.ownerId);
      expect(saved.meetingKind, MeetingKind.lab);
      expect(
        [saved.weekday, saved.startMinute, saved.endMinute],
        [7, 555, 630],
      );
      expect(saved.room, 'B12');
      expect(saved.timeZone, fixture.timeZone);
      expect(await repos.meetings.list(TaskMode.personal), isEmpty);

      await tap('Edit meeting');
      await tap('Tutorial');
      await enter('room', 'C01');
      await tap('Save meeting');
      await waitFor('Tutorial · C01');
      final edited = (await repos.meetings.forCourse('course-a')).single;
      expect(edited.metadata.id, saved.metadata.id);
      expect(edited.metadata.createdAt, saved.metadata.createdAt);
      await expectLater(
        repos.meetings.update(saved),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.conflict,
          ),
        ),
      );
      await tap('Archive meeting');
      await tap('Archive');
      await waitFor(
        'No weekly meetings yet. Add a lecture, lab or tutorial for this course.',
      );
      expect(await repos.meetings.forCourse('course-a'), isEmpty);
      expect(
        (await repos.meetings.fetch(
          saved.metadata.id,
          TaskMode.campus,
        ))!.archived,
        isTrue,
      );
      expect(
        (await repos.meetings.forCourse('course-b')).single.metadata.id,
        'other-lecture',
      );
    },
  );
}
