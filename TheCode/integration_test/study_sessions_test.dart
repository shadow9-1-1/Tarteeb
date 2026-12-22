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
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  // Advance frames explicitly while waiting for Firestore and branch changes.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  testWidgets(
    'FR-C09 / FR-C11 scheduled and assignment focus update course progress across reload',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError(
          'Study session tests require local Firebase emulators.',
        );
      }
      final clients = (await initializeFirebase(firebase))!;
      final account = await clients.auth.createUserWithEmailAndPassword(
        email:
            'study_sessions-${DateTime.now().microsecondsSinceEpoch}@example.test',
        password: 'Emulator-study_sessions-123!',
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
      var now = DateTime.utc(2027, 1, 12, 7, 15);
      final owner = repos.profile.ownerId;
      await repos.profile.create(
        UserDocument(
          metadata: DocumentMetadata(id: owner, ownerId: owner),
          displayName: 'Student',
          timeZone: 'Africa/Cairo',
          defaultModeSelected: true,
        ),
      );
      await repos.courses.create(
        CourseDocument(
          metadata: DocumentMetadata(id: 'course-1', ownerId: owner),
          code: 'CS402',
          title: 'App Development',
          term: 'Spring',
        ),
      );

      // A completed assignment and an open assignment share the same course.
      // An earlier assignment run contributes even before a study plan exists.
      for (final id in ['report', 'quiz']) {
        await repos.tasks.create(
          TaskDocument(
            metadata: DocumentMetadata(id: id, ownerId: owner),
            mode: TaskMode.campus,
            title: id,
            courseId: 'course-1',
            status: id == 'report' ? TaskStatus.completed : TaskStatus.toDo,
          ),
        );
      }
      await repos.focus.create(
        FocusDocument(
          metadata: DocumentMetadata(id: 'review', ownerId: owner),
          mode: TaskMode.campus,
          taskId: 'report',
          startedAt: now.subtract(const Duration(minutes: 2)),
          endedAt: now,
          durationSeconds: 55,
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
          createApp(config, firebase: clients, dashboardClock: () => now),
        );
        await waitFor(find.byType(HomeScreen));
        await tester.pumpAndSettle();
      }

      Future<void> openCourse() async {
        await mount();
        router().go('/campus/courses/course-1');
        await waitFor(find.text('Schedule study session'));
        await tester.pumpAndSettle();
      }

      await openCourse();
      await waitFor(find.text('1 of 2 completed · 50%'));
      await waitFor(find.text('0 min 55 sec'));
      await tap(find.text('Schedule study session'));
      for (final field in {
        'date': '2027-01-12',
        'time': '09:15',
        'duration': '35',
      }.entries) {
        final input = find.byKey(ValueKey('study-${field.key}'));
        await tester.ensureVisible(input);
        await tester.enterText(input, field.value);
        await tester.pumpAndSettle();
      }
      await tap(find.text('Save study session'));
      const planned = '35 min planned · 0 min 0 sec focused';
      await waitFor(find.text(planned));
      final plan = (await repos.calendar.list(TaskMode.campus)).single;
      expect(plan.isStudySession, isTrue);
      expect(plan.startsAt, now);
      expect(plan.sourceId, 'course-1');
      expect(await repos.calendar.list(TaskMode.personal), isEmpty);
      expect(await repos.calendar.exams(), isEmpty);

      await openCourse();
      await waitFor(find.text(planned));
      await waitFor(find.text('0 min 55 sec'));
      await tap(find.text('Open focus timer'));
      await waitFor(find.text('Study session · 35 min'));
      expect(find.text('35:00'), findsOneWidget);
      await tap(find.text('Start focus'));
      await waitFor(find.text('Pause'));
      now = now.add(const Duration(seconds: 65));
      await tap(find.text('Finish'));
      await waitFor(find.text('1m 5s focused'));
      final receipt = (await repos.focus.forCourse('course-1')).single;
      expect(receipt.studySessionId, plan.metadata.id);
      expect(receipt.durationSeconds, 65);
      expect(await repos.focus.list(TaskMode.personal), isEmpty);
      await tap(find.text('Back to courses'));
      const result = '35 min planned · 1 min 5 sec focused';
      await waitFor(find.text(result));
      await waitFor(find.text('2 min'));
      await waitFor(find.text('2 saved focus sessions'));
      final quiz = (await repos.tasks.fetch('quiz', TaskMode.campus))!;
      await repos.tasks.update(
        PlanningDocument.fromFields(quiz.metadata, quiz.kind, {
          ...quiz.fields,
          'status': 'completed',
        }) as TaskDocument,
      );
      await tap(find.text('Refresh'));
      await waitFor(find.text('2 of 2 completed · 100%'));
      await openCourse();
      await waitFor(find.text(result));
      await waitFor(find.text('2 min'));
      await waitFor(find.text('All assignments complete'));
    },
  );
}
