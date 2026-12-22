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

void main() {
  // Advance frames explicitly while waiting for Firestore and branch changes.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  testWidgets(
    'FR-C14 links and notes persist for one Campus course after reload',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('Resource tests require local Firebase emulators.');
      }
      final clients = (await initializeFirebase(firebase))!;
      final account = await clients.auth.createUserWithEmailAndPassword(
        email:
            'resources-${DateTime.now().microsecondsSinceEpoch}@example.test',
        password: 'Emulator-resources-123!',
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
            dashboardClock: () => DateTime.utc(2027, 1, 1),
          ),
        );
        await waitFor(find.byType(HomeScreen));
        await tester.pumpAndSettle();
      }

      await mount();
      await tap(find.text('Resources'));
      await tap(find.byKey(const ValueKey('resources-alpha')));
      await waitFor(find.text('No resources yet'));
      await tap(find.text('Add resource'));
      const link = 'https://example.org/week-3?group=a#lab';
      const note = 'Bring the worksheet.\nReview section three.';
      await tester.enterText(find.byKey(const ValueKey('resource-url')), link);
      await tester.enterText(
        find.byKey(const ValueKey('resource-notes')),
        note,
      );
      await tester.pumpAndSettle();
      await tap(find.text('Save resource'));
      await waitFor(find.text('Open link'));
      final saved = (await repos.courseResources.forCourse('alpha')).single;
      expect(saved.url, link);
      expect(saved.notes, note);
      expect(saved.metadata.ownerId, owner);
      expect(await repos.courseResources.forCourse('beta'), isEmpty);

      await tap(find.text('Personal'));
      await waitFor(find.byType(PersonalDayScreen));
      expect(find.text('Open link'), findsNothing);
      await tap(find.text('Campus'));
      await waitFor(find.text('Open link'));
      await mount();
      router().go('/campus/resources/alpha');
      await waitFor(find.byKey(ValueKey('resource-${saved.metadata.id}')));
      await waitFor(find.text(link));
      await waitFor(find.text(note));
      router().go('/campus/resources/beta');
      await waitFor(find.text('No resources yet'));
    },
  );
}
