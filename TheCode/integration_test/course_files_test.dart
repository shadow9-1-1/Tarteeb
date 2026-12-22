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

void main() {
  // Advance frames explicitly while waiting for Firestore and branch changes.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  testWidgets(
    'FR-C15 a private image survives remount and saves byte for byte',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('File tests require local Firebase emulators.');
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

      // Keep the real picker adapter and replace only the Android dialogs.
      final data = (await rootBundle.load('assets/branding/launcher.png'))
          .buffer
          .asUint8List();
      final input = File('${Directory.systemTemp.path}/lecture.png');
      await input.writeAsBytes(data, flush: true);
      const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
      final messenger = tester.binding.defaultBinaryMessenger;
      Uint8List? saved;
      const name = 'محاضرة.png';
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'custom':
            expect(call.arguments['allowMultipleSelection'], false);
            return [
              {'name': name, 'size': data.length, 'path': input.path},
            ];
          case 'save':
            expect(call.arguments['fileName'], name);
            saved = call.arguments['bytes'] as Uint8List;
            return 'content://test/copy.png';
          case 'clear':
            return null;
          default:
            throw UnsupportedError(call.method);
        }
      });
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        if (await input.exists()) await input.delete();
      });
      await mount();
      await tap(find.text('Resources'));
      await tap(find.byKey(const ValueKey('resources-alpha')));
      await tap(find.text('Attach file'));
      await tap(find.text('Upload file'));
      await waitFor(find.text('File attached.'));
      await waitFor(find.text(name));
      final store = OwnerDocumentStore(
        auth: clients.auth,
        firestore: clients.firestore,
      );
      final ids = await store.listCourseFiles('alpha', (id, data) => id);
      expect(ids, hasLength(1));
      expect(await store.listCourseFiles('beta', (id, data) => id), isEmpty);
      await tap(find.text('Personal'));
      await waitFor(find.byType(PersonalDayScreen));
      expect(find.text('Attach file'), findsNothing);
      expect(find.text(name), findsNothing);
      await mount();
      router().go('/campus/resources/alpha');
      await waitFor(find.byKey(ValueKey('material-${ids.single}')));
      await tap(find.text('Save a copy'));
      await waitFor(find.text('Copy saved.'));
      expect(saved, orderedEquals(data));
      await tap(find.byTooltip('Remove file'));
      await tap(find.text('Remove file'));
      await waitFor(find.text('File removed.'));
      expect(await store.listCourseFiles('alpha', (id, data) => id), isEmpty);
    },
  );
}
