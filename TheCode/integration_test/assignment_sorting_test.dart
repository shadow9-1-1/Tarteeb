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
import 'package:tarteeb/features/campus/domain/assignment_order.dart';
import 'package:tarteeb/features/campus/domain/course_form.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/presentation/task_detail_screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-C06 sorts persisted assignments, restores the URL and isolates owners and modes',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError(
          'Assignment sorting tests require local Firebase emulators.',
        );
      }
      final clients = (await initializeFirebase(firebase))!;
      const password = 'Emulator-sorting-123!';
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
        final email = 'sorting-$name-$suffix@example.test';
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
          reason: 'Assignment list did not reach the expected state.',
        );
      }

      GoRouter router() => GoRouter.of(tester.element(find.byType(HomeScreen)));
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(createApp(config, firebase: clients));
        await tester.pumpAndSettle();
        await waitFor(() => find.byType(HomeScreen).evaluate().isNotEmpty);
      }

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

      final rows = find.byWidgetPredicate(
        (w) =>
            w is Card &&
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('assignment-row-'),
      );
      Future<void> expectOrder(List<String> expected) async {
        await waitFor(() => rows.evaluate().isNotEmpty);
        await tester.ensureVisible(
          find.byType(DropdownButtonFormField<AssignmentSort>),
        );
        await tester.pumpAndSettle();
        final seen = <String>[];
        for (var i = 0; i < 12 && seen.length < expected.length; i++) {
          for (final card in tester.widgetList<Card>(rows)) {
            final id = (card.key! as ValueKey<String>).value.replaceFirst(
              'assignment-row-',
              '',
            );
            if (!seen.contains(id)) seen.add(id);
          }
          if (seen.length < expected.length) {
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, -300),
            );
            await tester.pumpAndSettle();
          }
        }
        expect(seen, expected);
      }

      final store = await account('alice');
      DocumentMetadata meta(String id) =>
          DocumentMetadata(id: id, ownerId: store.ownerId);
      final alpha = CourseDocument(
        metadata: meta('alpha'),
        code: 'CS101',
        title: 'Computing',
        term: 'Fall',
      );
      final beta = CourseDocument(
        metadata: meta('beta'),
        code: 'CS101',
        title: 'Computing',
        term: 'Spring',
      );
      for (final course in [alpha, beta]) {
        await store.create(DocumentCodecs.courses, course);
      }
      for (final (id, course, date) in [
        ('early', 'beta', '2027-01-01'),
        ('later', 'alpha', '2027-01-03'),
        ('middle', 'alpha', '2027-01-02'),
      ]) {
        await store.create(
          DocumentCodecs.tasks,
          TaskDocument(
            metadata: meta(id),
            mode: TaskMode.campus,
            title: '$id assignment',
            courseId: course,
            dueDate: date,
          ),
        );
      }
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('personal'),
          mode: TaskMode.personal,
          title: 'Private personal task',
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('generic'),
          mode: TaskMode.campus,
          title: 'Unlinked Campus task',
        ),
      );
      final savedBeta = (await store.read(DocumentCodecs.courses, 'beta'))!;
      await store.update(DocumentCodecs.courses, archiveCourse(savedBeta));

      await mount();
      await go('/campus/tasks');
      await tap(find.text('View assignments'));
      await expectOrder(['early', 'middle', 'later']);
      expect(
        find.text('CS101 · Computing (Spring) · Archived'),
        findsOneWidget,
      );
      expect(find.text('Unlinked Campus task'), findsNothing);
      expect(find.text('Private personal task'), findsNothing);
      await tap(find.byType(DropdownButtonFormField<AssignmentSort>));
      await tap(find.text('Course').last);
      await expectOrder(['middle', 'later', 'early']);
      final savedLocation = router().routeInformationProvider.value.uri
          .toString();
      expect(savedLocation, AssignmentSort.course.location);
      final middle = find.byKey(const ValueKey('assignment-row-middle'));
      await tap(
        find.descendant(of: middle, matching: find.text('Open assignment')),
      );
      expect(
        tester.widget<TaskDetailScreen>(find.byType(TaskDetailScreen)).taskId,
        'middle',
      );
      router().pop();
      await tester.pumpAndSettle();
      await expectOrder(['middle', 'later', 'early']);
      expect(
        router().routeInformationProvider.value.uri.toString(),
        savedLocation,
      );

      // Recreate the app and reopen its saved URL as on a reload/deep link.
      await mount();
      await go(savedLocation);
      await expectOrder(['middle', 'later', 'early']);
      final savedAlpha = (await store.read(DocumentCodecs.courses, 'alpha'))!;
      final renamed = PlanningDocument.fromFields(
        savedAlpha.metadata,
        savedAlpha.kind,
        {...savedAlpha.fields, 'code': 'ZZ101'},
      ) as CourseDocument;
      await store.update(DocumentCodecs.courses, renamed);
      await tap(find.text('Refresh'));
      await expectOrder(['early', 'middle', 'later']);
      await go('/personal/tasks');
      expect(find.text('View assignments'), findsNothing);
      expect(find.text('Sort assignments by'), findsNothing);
      expect(find.text('early assignment'), findsNothing);

      await account('bob');
      await mount();
      await go(savedLocation);
      await waitFor(
        () => find.text('No assignments yet').evaluate().isNotEmpty,
      );
      expect(rows, findsNothing);
      expect(find.text('early assignment'), findsNothing);
    },
  );
}
