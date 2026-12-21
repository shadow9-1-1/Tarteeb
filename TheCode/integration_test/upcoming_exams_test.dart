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
import 'package:tarteeb/features/campus/presentation/upcoming_exams_screen.dart';
import 'package:tarteeb/features/personal/presentation/personal_day_screen.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../test/support/upcoming_exams.dart';

void main() {
  // Advance frames explicitly while waiting for Firestore and branch changes.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  testWidgets(
    'FR-C08 course exams count down across navigation, reload and expiry',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError(
          'UpcomingExams tests require local Firebase emulators.',
        );
      }
      final clients = (await initializeFirebase(firebase))!;
      final account = await clients.auth.createUserWithEmailAndPassword(
        email:
            'upcoming_exams-${DateTime.now().microsecondsSinceEpoch}@example.test',
        password: 'Emulator-upcoming_exams-123!',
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
      var now = examNow;
      final data = examFixture(repos.profile.ownerId);
      await repos.profile.create(data.whereType<UserDocument>().single);
      for (final course in data.whereType<CourseDocument>()) {
        await repos.courses.create(course);
      }
      for (final event in data.whereType<CalendarDocument>()) {
        await repos.calendar.create(event);
      }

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
          createApp(config, firebase: clients, dashboardClock: () => now),
        );
        await waitFor(find.byType(HomeScreen));
        await tester.pumpAndSettle();
      }

      await mount();
      await tap(find.text('Upcoming exams'));
      await waitFor(find.text('Starts in 1 hr 15 min'));
      expect(router().routeInformationProvider.value.uri.path, '/campus/exams');
      expect(find.text('90 min · Hall A'), findsOneWidget);
      final exams = await repos.calendar.exams();
      expect(
        exams.map((e) => e.metadata.id),
        unorderedEquals(['ended', 'later', 'next']),
      );
      expect(await repos.calendar.list(TaskMode.personal), isEmpty);
      await tap(find.text('90 min · Hall A'));
      await waitFor(find.text('Add exam'));
      expect(find.text('CS402 · App Development'), findsOneWidget);
      await tap(find.text('Upcoming exams'));
      await waitFor(find.text('Starts in 1 hr 15 min'));
      await tap(find.text('Personal'));
      await waitFor(find.byType(PersonalDayScreen));
      await waitFor(find.text('2026-12-02 · Africa/Cairo'));
      await tester.pumpAndSettle();
      expect(find.byType(UpcomingExamsScreen), findsNothing);
      expect(find.text('Upcoming exams'), findsNothing);
      await tap(find.text('Campus'));
      await waitFor(find.text('Starts in 1 hr 15 min'));
      now = examNow.add(const Duration(minutes: 75));
      await mount();
      router().go('/campus/exams');
      await waitFor(find.text('In progress · 1 hr 30 min left'));
      now = examNow.add(const Duration(minutes: 165));
      await tap(find.byTooltip('Refresh exams'));
      await waitFor(find.text('90 min · Hall B'));
      expect(find.text('90 min · Hall A'), findsNothing);
      final saved = (await repos.calendar.fetch('later', TaskMode.campus))!;
      await repos.calendar.update(
        PlanningDocument.fromFields(saved.metadata, saved.kind, {
          ...saved.fields,
          'archived': true,
        }) as CalendarDocument,
      );
      await tap(find.byTooltip('Refresh exams'));
      await waitFor(find.text('No upcoming exams'));
    },
  );
}
