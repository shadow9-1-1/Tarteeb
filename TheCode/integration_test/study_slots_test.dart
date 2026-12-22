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

import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  // Advance frames explicitly while waiting for Firestore and branch changes.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  testWidgets(
    'FR-C17 checks the whole timetable and saves one confirmed study slot',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('Study slot tests require local Firebase emulators.');
      }
      final clients = (await initializeFirebase(firebase))!;
      final account = await clients.auth.createUserWithEmailAndPassword(
        email: 'slots-${DateTime.now().microsecondsSinceEpoch}@example.test',
        password: 'Emulator-slots-123!',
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
          timeZone: 'UTC',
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
      await repos.courses.create(
        CourseDocument(
          metadata: DocumentMetadata(id: 'beta', ownerId: owner),
          code: 'CS402',
          title: 'Computing',
          term: 'Spring',
          credits: 1,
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
            dashboardClock: () => DateTime.utc(2027, 1, 4, 7),
          ),
        );
        await waitFor(find.byType(HomeScreen));
        await tester.pumpAndSettle();
      }

      await repos.meetings.create(
        MeetingDocument(
          metadata: DocumentMetadata(id: 'lecture', ownerId: owner),
          courseId: 'beta',
          title: 'Lecture',
          meetingKind: MeetingKind.lecture,
          weekday: 1,
          startMinute: 480,
          endMinute: 540,
          validFrom: '2027-01-04',
          validUntil: '2027-01-11',
          timeZone: 'UTC',
        ),
      );
      await mount();
      const path = '/campus/study-slots?course=alpha';
      router().go(path);
      await waitFor(find.text('09:00 – 09:25'));
      await tap(find.text('Review slot').first);
      expect(await repos.calendar.list(TaskMode.campus), isEmpty);
      await tap(find.text('Save study session'));
      await waitFor(find.text('09:25 – 09:50'));
      final saved = (await repos.calendar.list(TaskMode.campus)).single;
      expect(saved.isStudySession, isTrue);
      expect(saved.sourceId, 'alpha');
      expect(saved.metadata.ownerId, owner);
      expect(saved.startsAt, DateTime.utc(2027, 1, 4, 9));
      expect(saved.durationMinutes, 25);

      await tap(find.text('Personal'));
      await waitFor(find.byType(PersonalDayScreen));
      expect(find.text('Free study slots'), findsNothing);
      await tap(find.text('Campus'));
      await waitFor(find.text('09:25 – 09:50'));
      await mount();
      router().go(path);
      await waitFor(find.text('09:25 – 09:50'));
      expect(find.text('09:00 – 09:25'), findsNothing);
    },
  );
}
