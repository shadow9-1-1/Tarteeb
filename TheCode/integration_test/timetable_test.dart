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
import 'package:tarteeb/features/campus/presentation/timetable_screen.dart';
import 'package:tarteeb/features/personal/presentation/personal_day_screen.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../test/support/timetable.dart';

void main() {
  // Advance frames explicitly while waiting for Firestore and branch changes.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  testWidgets(
    'FR-C04 / FR-C12 / FR-I01 weekly classes and kept conflicts survive navigation and reload',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('Timetable tests require local Firebase emulators.');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final clients = (await initializeFirebase(firebase))!;
      final account = await clients.auth.createUserWithEmailAndPassword(
        email:
            'timetable-${DateTime.now().microsecondsSinceEpoch}@example.test',
        password: 'Emulator-timetable-123!',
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
      final data = timetableFixture(repos.profile.ownerId);
      await repos.profile.create(data.whereType<UserDocument>().single);
      for (final course in data.whereType<CourseDocument>()) {
        await repos.courses.create(course);
      }
      for (final meeting in data.whereType<MeetingDocument>()) {
        await repos.meetings.create(meeting);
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
          createApp(
            config,
            firebase: clients,
            dashboardClock: () => timetableNow,
          ),
        );
        await waitFor(find.byType(HomeScreen));
        await tester.pumpAndSettle();
      }

      Future<void> checkMonday(String label) async {
        await waitFor(find.byTooltip('Next week'));
        await tester.pumpAndSettle();
        await waitFor(find.text(label));
        final early = find.text('09:00–10:00');
        final late = find.text('14:00–15:00');
        expect(
          tester.getTopLeft(find.text(label)).dy,
          lessThan(tester.getTopLeft(early).dy),
        );
        expect(
          tester.getTopLeft(early).dy,
          lessThan(tester.getTopLeft(late).dy),
        );
      }

      await mount();
      await tap(find.text('Weekly timetable'));
      await checkMonday('Monday · Nov 30');
      await tap(find.byTooltip('Next week'));
      await checkMonday('Monday · Dec 7');
      await waitFor(find.text('No schedule conflicts this week.'));
      final link = router().routeInformationProvider.value.uri.toString();
      expect(link, '/campus/classes?week=2026-12-07');
      await tap(find.text('State management'));
      await waitFor(find.text('Weekly meetings'));
      expect(find.text('CS402 · App Development'), findsOneWidget);
      await tap(find.text('Schedule study session'));
      for (final field in {
        'date': '2026-12-07',
        'time': '09:30',
        'duration': '35',
      }.entries) {
        final input = find.byKey(ValueKey('study-${field.key}'));
        await tester.ensureVisible(input);
        await tester.enterText(input, field.value);
        await tester.pumpAndSettle();
      }
      const interval = '2026-12-07 09:30–10:00 · Africa/Cairo';
      await tap(find.text('Save study session'));
      await waitFor(find.text(interval));
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('CS402 · State management · Fall'),
        ),
        findsOneWidget,
      );
      await tap(find.text('Adjust time'));
      expect(await repos.calendar.list(TaskMode.campus), isEmpty);
      await tap(find.text('Save study session'));
      await tap(find.text('Keep both'));
      await waitFor(find.text('Open focus timer'));
      expect(
        (await repos.calendar.list(TaskMode.campus)).single.sourceId,
        'software',
      );
      await tap(find.text('Weekly timetable'));
      await checkMonday('Monday · Dec 7');
      await waitFor(find.text('1 schedule conflict'));
      await waitFor(find.text(interval));
      await tap(find.text('Personal'));
      await waitFor(find.byType(PersonalDayScreen));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('2026-12-02 · Africa/Cairo'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await waitFor(find.text('2026-12-02 · Africa/Cairo'));
      await tester.pumpAndSettle();
      expect(find.byType(TimetableScreen), findsNothing);
      expect(find.text(interval), findsNothing);
      expect(find.text('Weekly timetable'), findsNothing);
      await tap(find.text('Campus'));
      await checkMonday('Monday · Dec 7');

      final saved = (await repos.meetings.fetch('lecture-1', TaskMode.campus))!;
      await repos.meetings.update(
        PlanningDocument.fromFields(saved.metadata, saved.kind, {
          ...saved.fields,
          'room': 'B201',
        }) as MeetingDocument,
      );
      await mount();
      router().go(link);
      await tester.pumpAndSettle();
      await checkMonday('Monday · Dec 7');
      expect(find.text('Lecture · B201 · Fall'), findsOneWidget);
      await waitFor(find.text(interval));
      await tap(find.byTooltip('Next week'));
      await waitFor(find.text('No classes this week'));
      await waitFor(find.text('No schedule conflicts this week.'));
    },
  );
}
