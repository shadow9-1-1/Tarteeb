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
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  testWidgets(
    'FR-C07 saves one course exam, reloads it and rejects stale course links',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('Exam tests require local Firebase emulators.');
      }
      final clients = (await initializeFirebase(firebase))!;
      final account = await clients.auth.createUserWithEmailAndPassword(
        email: 'exams-${DateTime.now().microsecondsSinceEpoch}@example.test',
        password: 'Emulator-exams-123!',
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
        await waitFor('Add exam');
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
        final finder = find.byKey(ValueKey('exam-$field'));
        await tester.ensureVisible(finder);
        await tester.enterText(finder, value);
        await tester.pumpAndSettle();
      }

      await mount();
      await tap('Add exam');
      await enter('date', '2027-01-12');
      await enter('time', '09:15');
      await enter('duration', '0');
      await enter('location', 'Hall B');
      await tap('Save exam');
      expect(
        find.text('Enter a positive whole number of minutes.'),
        findsOneWidget,
      );
      expect(await repos.calendar.list(TaskMode.campus), isEmpty);
      await enter('duration', '90');
      await tap('Save exam');
      await waitFor('90 min · Hall B');
      await mount();
      expect(find.text('2027-01-12 09:15 · Africa/Cairo'), findsOneWidget);
      expect(find.text('90 min · Hall B'), findsOneWidget);
      final exam = (await repos.calendar.list(TaskMode.campus)).single;
      expect(exam.isExam, isTrue);
      expect(exam.sourceId, 'course-a');
      expect(exam.metadata.ownerId, store.ownerId);
      expect(exam.startsAt, DateTime.utc(2027, 1, 12, 7, 15));
      expect(exam.endsAt, DateTime.utc(2027, 1, 12, 8, 45));
      expect(exam.durationMinutes, 90);
      expect(exam.location, 'Hall B');
      expect(await repos.calendar.list(TaskMode.personal), isEmpty);

      final course = (await repos.courses.fetch('course-a', TaskMode.campus))!;
      await repos.courses.update(
        PlanningDocument.fromFields(course.metadata, course.kind, {
          ...course.fields,
          'archived': true,
        }) as CourseDocument,
      );
      for (final id in ['course-a', 'missing']) {
        final invalid = PlanningDocument.fromFields(
          repos.calendar.newMetadata(),
          exam.kind,
          {...exam.fields, 'sourceId': id},
        ) as CalendarDocument;
        await expectLater(
          repos.calendar.create(invalid),
          throwsA(
            isA<RepositoryFailure>().having(
              (e) => e.kind,
              'kind',
              FailureKind.conflict,
            ),
          ),
        );
      }
      expect(
        (await repos.calendar.list(TaskMode.campus)).single.metadata.id,
        exam.metadata.id,
      );
    },
  );
}
