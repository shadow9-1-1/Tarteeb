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

  testWidgets('FR-C13 GPA uses saved credits, grades and scale after reload', (
    tester,
  ) async {
    final config = AppConfig.parse(
      environment: const String.fromEnvironment('APP_ENV'),
      flavor: appFlavor,
    );
    final firebase = FirebaseConfig.fromEnvironment(config);
    if (firebase.mode != FirebaseMode.emulator) {
      throw StateError('GPA tests require local Firebase emulators.');
    }
    final clients = (await initializeFirebase(firebase))!;
    final account = await clients.auth.createUserWithEmailAndPassword(
      email: 'gpa-${DateTime.now().microsecondsSinceEpoch}@example.test',
      password: 'Emulator-gpa-123!',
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
        grade: 'B',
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
    await tap(find.text('GPA estimator'));
    await waitFor(find.text('3.00 / 4'));
    final editGrade = find.byKey(const ValueKey('edit-grade-alpha'));
    // On small screens the lazy list has not yet built the first course.
    final list = find
        .ancestor(
          of: find.text('GPA estimate'),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(editGrade, 140, scrollable: list);
    await tester.pumpAndSettle();
    await tap(editGrade);
    final credits = find.byKey(const ValueKey('gpa-credits'));
    await tester.enterText(credits, '3');
    await tester.pumpAndSettle();
    await tap(find.text('A · 4'));
    await tap(find.text('Save grade'));
    await waitFor(find.text('3.75 / 4'));
    final course = (await repos.courses.fetch('alpha', TaskMode.campus))!;
    expect(course.grade, 'A');
    expect(course.credits, 3);
    await tap(find.text('Configure grading scale'));
    final points = find.byKey(const ValueKey('gpa-points-0'));
    await tester.ensureVisible(points);
    await tester.enterText(points, '5');
    await tester.pumpAndSettle();
    await tap(find.text('Save scale'));
    await waitFor(find.text('4.50 / 5'));
    expect((await repos.profile.fetch())!.gradingScale!['A'], 5);
    await tap(find.text('Personal'));
    await waitFor(find.byType(PersonalDayScreen));
    expect(find.text('GPA estimate'), findsNothing);
    await tap(find.text('Campus'));
    await waitFor(find.text('4.50 / 5'));
    await mount();
    router().go('/campus/gpa');
    await waitFor(find.text('4.50 / 5'));
    await waitFor(find.text('2 of 2 courses included · 4 credits'));
  });
}
