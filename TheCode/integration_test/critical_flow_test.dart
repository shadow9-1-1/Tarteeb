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
import 'package:tarteeb/core/widgets/app_button.dart';
import 'package:tarteeb/core/widgets/app_text_field.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'support/critical_flow_fixtures.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const phase = String.fromEnvironment('CRITICAL_FLOW_PHASE');

  testWidgets('critical authentication, modes and tasks: $phase', (
    tester,
  ) async {
    final appConfig = AppConfig.parse(
      environment: const String.fromEnvironment('APP_ENV'),
      flavor: appFlavor,
    );
    final config = FirebaseConfig.fromEnvironment(appConfig);
    if (config.mode != FirebaseMode.emulator ||
        !['write', 'read', 'signed-out'].contains(phase)) {
      throw StateError(
        'Run tool/verify_critical_flow.ps1 with demo emulators.',
      );
    }
    final clients = (await initializeFirebase(config))!;
    expect(clients.app.options.projectId, 'demo-tarteeb');
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      // Native Auth deliberately survives between runner-controlled processes.
      // The runner clears the disposable backend even if an assertion fails.
    });

    Future<void> settle() => tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 30),
    );
    GoRouter router() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
            as GoRouter;
    String path() => router().routeInformationProvider.value.uri.path;
    Finder action(String label) => find.widgetWithText(AppButton, label);
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await settle();
      await tester.tap(target);
      await settle();
    }

    Finder input(String label) => find.descendant(
      of: find.widgetWithText(AppTextField, label),
      matching: find.byType(TextFormField),
    );
    Future<void> enter(String label, String value) async {
      await tester.ensureVisible(input(label));
      await tester.enterText(input(label), value);
      await settle();
    }

    Future<void> credentials() async {
      await tester.enterText(
        find.byType(TextFormField).first,
        CriticalFlowFixtures.email,
      );
      await tester.enterText(
        find.byType(TextFormField).last,
        CriticalFlowFixtures.password,
      );
    }

    Future<void> openTasks(TaskMode mode) async {
      final label = CriticalFlowFixtures.label(mode);
      await tap(find.text(label).last);
      // Switching branches restores its previous screen; tapping the active
      // destination again returns to that mode's dashboard.
      if (path() != '/${mode.name}') await tap(find.text(label).last);
      expect(path(), '/${mode.name}');
      await tap(find.text('$label tasks'));
      expect(path(), '/${mode.name}/tasks');
    }

    Future<void> reveal(String title) async {
      await tester.scrollUntilVisible(
        find.text(title),
        180,
        scrollable: find.byType(Scrollable).last,
        maxScrolls: 20,
      );
      await settle();
      expect(find.text(title), findsOneWidget);
    }

    Future<Map<String, Map<String, dynamic>>> serverTasks() async {
      final owner = clients.auth.currentUser!.uid;
      final snapshot = await clients.firestore
          .collection('users/$owner/tasks')
          .get(const GetOptions(source: Source.server));
      for (final doc in snapshot.docs) {
        expect(doc.data()['ownerId'], owner);
        expect(doc.metadata.hasPendingWrites, isFalse);
        expect(doc.data()['createdAt'], isA<Timestamp>());
        expect(doc.data()['updatedAt'], isA<Timestamp>());
      }
      return {for (final doc in snapshot.docs) doc.id: doc.data()};
    }

    Future<void> verifyPersistedTasks() async {
      final records = await serverTasks();
      expect(records, hasLength(4));
      for (final mode in TaskMode.values) {
        final seed = records[CriticalFlowFixtures.seedId(mode)]!;
        expect(seed['title'], CriticalFlowFixtures.seedTitle(mode));
        expect(seed['mode'], mode.name);
        expect(seed['status'], 'toDo');
        expect(seed['notes'], 'Unchanged isolation sentinel');
        final edited = records.values.singleWhere(
          (record) => record['title'] == CriticalFlowFixtures.editedTitle(mode),
        );
        expect(edited['mode'], mode.name);
        expect(edited['status'], 'completed');
        expect(edited['priority'], 'high');
        expect(edited['notes'], CriticalFlowFixtures.notes(mode));
        expect(edited['archived'], false);
        await openTasks(mode);
        await reveal(CriticalFlowFixtures.seedTitle(mode));
        await reveal(CriticalFlowFixtures.editedTitle(mode));
        final tile = find.ancestor(
          of: find.text(CriticalFlowFixtures.editedTitle(mode)),
          matching: find.byType(ListTile),
        );
        expect(
          find.descendant(of: tile, matching: find.text('Completed')),
          findsOneWidget,
        );
        final other = mode == TaskMode.campus
            ? TaskMode.personal
            : TaskMode.campus;
        expect(find.text(CriticalFlowFixtures.seedTitle(other)), findsNothing);
        expect(
          find.text(CriticalFlowFixtures.editedTitle(other)),
          findsNothing,
        );
        // A wrong-mode deep link must not expose detail OR edit controls.
        final id = records.entries
            .singleWhere((entry) => entry.value == edited)
            .key;
        for (final suffix in ['', '/edit']) {
          router().go('/${other.name}/tasks/$id$suffix');
          await settle();
          expect(find.text('Task not found'), findsOneWidget);
          expect(
            find.text(CriticalFlowFixtures.editedTitle(mode)),
            findsNothing,
          );
          expect(input('Task title'), findsNothing);
        }
      }
    }

    await tester.pumpWidget(createApp(appConfig, firebase: clients));
    await settle();
    if (phase == 'signed-out') {
      expect(clients.auth.currentUser, isNull);
      expect(find.byTooltip('Sign out'), findsNothing);
      for (final mode in TaskMode.values) {
        router().go('/${mode.name}/tasks');
        await settle();
        expect(path(), '/sign-in');
        expect(find.text(CriticalFlowFixtures.editedTitle(mode)), findsNothing);
      }
      expect(find.text('Sign in to Tarteeb'), findsOneWidget);
    } else if (phase == 'write') {
      expect(
        clients.auth.currentUser,
        isNull,
        reason: 'Runner clears app data',
      );
      // Start from the actual sign-in screen and use the registration link.
      router().go('/sign-in');
      await settle();
      await tap(action('New here? Create account'));
      await credentials();
      await tap(action('Create account'));
      expect(find.text('Choose your default mode'), findsOneWidget);
      expect(clients.auth.currentUser?.email, CriticalFlowFixtures.email);
      expect(await serverTasks(), isEmpty);
      await tap(find.text('Campus'));
      await tap(action('Save default mode'));
      expect(path(), '/campus');
      await CriticalFlowFixtures.seed(
        OwnerDocumentStore(auth: clients.auth, firestore: clients.firestore),
      );
      final seeds = await serverTasks();
      expect(seeds, hasLength(2));

      for (final mode in TaskMode.values) {
        await openTasks(mode);
        await reveal(CriticalFlowFixtures.seedTitle(mode));
        await tap(action('New task'));
        await enter('Task title', CriticalFlowFixtures.draftTitle(mode));
        await tap(action('Create task'));
        expect(path(), '/${mode.name}/tasks');
        await reveal(CriticalFlowFixtures.draftTitle(mode));
        final created = (await serverTasks()).entries.singleWhere(
          (entry) =>
              entry.value['title'] == CriticalFlowFixtures.draftTitle(mode),
        );
        expect(created.value['mode'], mode.name);
        expect(created.value['status'], 'toDo');
        await tap(find.text(CriticalFlowFixtures.draftTitle(mode)));
        expect(path(), '/${mode.name}/tasks/${created.key}');
        await tap(action('Edit task'));
        await enter('Task title', CriticalFlowFixtures.editedTitle(mode));
        await enter('Description (optional)', CriticalFlowFixtures.notes(mode));
        await tap(find.widgetWithText(ChoiceChip, 'High'));
        await tap(action('Save changes'));
        expect(path(), '/${mode.name}/tasks/${created.key}');
        expect(
          find.text(CriticalFlowFixtures.editedTitle(mode)),
          findsOneWidget,
        );
        await tap(find.widgetWithText(ChoiceChip, 'Completed'));
        final saved = (await serverTasks())[created.key]!;
        expect(saved['title'], CriticalFlowFixtures.editedTitle(mode));
        expect(saved['status'], 'completed');
        expect(saved['createdAt'], created.value['createdAt']);
        // Neither mode's seeded task may be modified by these UI actions.
        final after = await serverTasks();
        for (final seed in seeds.entries) {
          expect(after[seed.key], seed.value);
        }
      }
      await verifyPersistedTasks();
      // Save Personal as last mode while retaining Campus as initial default.
      await openTasks(TaskMode.personal);
    } else {
      // No login or reseeding: this is a new Android process and provider graph.
      expect(clients.auth.currentUser?.email, CriticalFlowFixtures.email);
      expect(path(), '/personal');
      final owner = clients.auth.currentUser!.uid;
      final profile =
          (await clients.firestore
                  .doc('users/$owner')
                  .get(const GetOptions(source: Source.server)))
              .data()!;
      expect(profile['defaultMode'], 'campus');
      expect(profile['defaultModeSelected'], true);
      expect(profile['lastMode'], 'personal');
      await verifyPersistedTasks();
      await openTasks(TaskMode.personal);
      final beforeLogout = await serverTasks();
      await tap(find.byTooltip('Sign out'));
      expect(clients.auth.currentUser, isNull);
      expect(router().canPop(), isFalse);
      expect(find.text('Personal tasks', skipOffstage: false), findsNothing);
      router().go('/campus/tasks');
      await settle();
      expect(path(), '/sign-in');
      // Start a normal login, without the protected deep link return target.
      router().go('/sign-in');
      await settle();
      await credentials();
      await tap(action('Sign in'));
      expect(clients.auth.currentUser!.uid, owner);
      expect(path(), '/personal');
      expect(await serverTasks(), beforeLogout);
      await verifyPersistedTasks();
      await tap(find.byTooltip('Sign out'));
      expect(clients.auth.currentUser, isNull);
    }
    expect(tester.takeException(), isNull);
  });
}
