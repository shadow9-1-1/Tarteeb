import 'dart:io';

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
    'FR-C18 Campus imports SS-to-ical once, keeps links and restores the week',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('Import tests require local Firebase emulators.');
      }
      final clients = (await initializeFirebase(firebase))!;
      final account = await clients.auth.createUserWithEmailAndPassword(
        email: 'import-${DateTime.now().microsecondsSinceEpoch}@example.test',
        password: 'Emulator-import-123!',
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
      // Establish the emulator connection before the first timed transaction.
      await clients.firestore
          .doc('users/$owner')
          .get(const GetOptions(source: Source.server));
      await repos.profile.create(
        UserDocument(
          metadata: DocumentMetadata(id: owner, ownerId: owner),
          timeZone: 'Africa/Cairo',
          displayName: 'Student',
          defaultModeSelected: true,
        ),
      );
      Future<void> waitFor(Finder finder) async {
        final limit = DateTime.now().add(const Duration(seconds: 45));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          finder,
          findsOneWidget,
          reason: tester
              .widgetList<Text>(find.byType(Text))
              .map((widget) => widget.data)
              .join(' | '),
        );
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
            dashboardClock: () => DateTime.utc(2027, 1, 1),
          ),
        );
        await waitFor(find.byType(HomeScreen));
        await tester.pumpAndSettle();
      }

      final input = File('${Directory.systemTemp.path}/calendar.ics');
      await input.writeAsString('''BEGIN:VCALENDAR
VERSION:2.0
PRODID:adamgibbons/ics
METHOD:PUBLISH
BEGIN:VEVENT
UID:fixture
SUMMARY:CS402 - Software Engineering (Lecture)
DTSTART:20270118T093000
DTEND:20270118T104500
LOCATION:Room 101
RRULE:FREQ=WEEKLY;UNTIL=20270520T074500Z
END:VEVENT
END:VCALENDAR
''', flush: true);
      const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'clear') return null;
        expect(call.method, 'custom');
        expect(call.arguments['allowedExtensions'], ['ics']);
        return [
          {
            'name': 'calendar.ics',
            'path': input.path,
            'size': await input.length(),
          },
        ];
      });
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        if (await input.exists()) await input.delete();
      });

      Future<void> review() async {
        await tap(find.text('Import schedule'));
        await tester.enterText(find.byType(TextFormField), 'Spring 2027');
        await tap(find.text('Choose .ics file'));
        await waitFor(find.text('Review schedule'));
      }

      await mount();
      router().go('/campus/classes');
      await review();
      expect(await repos.courses.list(TaskMode.campus), isEmpty);
      await tap(find.text('Confirm import'));
      await waitFor(find.text('Weekly classes added: 1'));
      await tap(find.text('View first week'));
      final row = find.text('CS402 · Software Engineering');
      await waitFor(row);
      final course = (await repos.courses.list(TaskMode.campus)).single;
      final meeting = (await repos.meetings.list(TaskMode.campus)).single;
      expect(meeting.courseId, course.metadata.id);
      expect(meeting.metadata.ownerId, owner);
      expect(meeting.startMinute, 570);
      await review();
      await tap(find.text('Confirm import'));
      await waitFor(find.text('These classes are already saved.'));
      await tap(find.text('Close'));
      expect(
        (await repos.meetings.list(TaskMode.campus)).single.metadata.id,
        meeting.metadata.id,
      );
      await tap(find.text('Personal'));
      await waitFor(find.byType(PersonalDayScreen));
      expect(find.text('Import schedule'), findsNothing);
      expect(row, findsNothing);
      await mount();
      router().go('/campus/classes?week=2027-01-18');
      await waitFor(row);
    },
  );
}
