import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/features/shared/focus/application/focus_session_records.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/data/preferences_focus_timer_repository.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S15 actual duration, timestamped receipts, restoration and owner isolation',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Focus session tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      var now = DateTime.utc(2026, 12, 8, 10);
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Focus-records-test-123!';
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
      await clients.auth.signOut();
      Future<OwnerDocumentStore> account(String name) async {
        final email = 'focus-records-$name-$suffix@example.test';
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
            timeZone: 'UTC',
            defaultMode: TaskMode.campus,
            defaultModeSelected: true,
          ),
        );
        return store;
      }

      final alice = await account('alice');
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          createApp(appConfig, firebase: clients, dashboardClock: () => now),
        );
        await tester.pumpAndSettle();
      }

      ProviderContainer container() => ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
      FocusTimerViewModel model() =>
          container().read(focusTimerViewModelProvider)!;
      Future<void> go(String path) async {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
        await tester.pumpAndSettle();
      }

      Future<void> waitFor(Finder finder) async {
        final limit = DateTime.now().add(const Duration(seconds: 20));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(finder, findsWidgets);
        await tester.pumpAndSettle();
      }

      Future<void> tap(String label) async {
        await waitFor(find.text(label));
        await tester.ensureVisible(find.text(label).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await mount();
      final ids = <TaskMode, String>{};
      for (final mode in TaskMode.values) {
        await go('/${mode.name}/focus');
        await tap('Start focus');
        await waitFor(find.text('Focus running'));
        final started = now;
        final id = model().state.timer!.sessionId!;
        ids[mode] = id;
        now = now.add(const Duration(milliseconds: 12600));
        await tap('Pause');
        await waitFor(find.text('Focus paused'));
        now = now.add(const Duration(minutes: 5));
        await mount();
        await go('/${mode.name}/focus');
        await waitFor(find.text('Focus paused'));
        expect(model().state.timer!.sessionId, id);
        await tap('Resume');
        await waitFor(find.text('Focus running'));
        now = now.add(const Duration(milliseconds: 2400));
        await tap('Finish');
        await waitFor(find.text('Focus session saved.'));
        final record = (await alice.list(DocumentCodecs.focus, mode)).single;
        expect(record.metadata.id, id);
        expect(record.startedAt, started);
        expect(record.endedAt, now);
        expect(record.durationSeconds, 15);
        expect(record.taskId, isNull);
        expect(record.courseId, isNull);
        await waitFor(find.text('0m 15s focused'));
        // Simulate a committed write whose local saved marker was lost.
        final json = model().state.timer!.toJson();
        json['session'] = {
          ...json['session']! as Map<String, Object?>,
          'recorded': false,
        };
        final receipt = FocusTimer.fromJson(json);
        final recorder = container().read(focusSessionRecorderProvider);
        await Future.wait([recorder.save(receipt), recorder.save(receipt)]);
        await PreferencesFocusTimerRepository(
          namespace: appConfig.environment.name,
        ).save(receipt);
        await mount();
        await go('/${mode.name}/focus');
        await waitFor(find.text('Focus session saved.'));
        expect((await alice.list(DocumentCodecs.focus, mode)), hasLength(1));
        expect(model().state.timer!.recorded, isTrue);
        // An interrupted running timer expires at its saved deadline on relaunch.
        await model().start(
          mode,
          FocusPhase.focus,
          FocusSettings(sessionMinutes: 1),
        );
        final deadline = model().state.timer!.deadline;
        now = now.add(const Duration(minutes: 3));
        await mount();
        await go('/${mode.name}/focus');
        await waitFor(find.text('Focus session saved.'));
        final sessions = await alice.list(DocumentCodecs.focus, mode);
        expect(sessions, hasLength(2));
        final expired = sessions.singleWhere(
          (session) => session.metadata.id != id,
        );
        expect(expired.endedAt, deadline);
        expect(expired.durationSeconds, 60);
        await model().configure(alice.ownerId, reload: true);
        expect(await alice.list(DocumentCodecs.focus, mode), hasLength(2));
      }
      await clients.auth.signOut();
      await account('bob');
      await mount();
      for (final entry in ids.entries) {
        await go('/${entry.key.name}/focus');
        await waitFor(find.text('No saved focus sessions yet.'));
        expect(model().state.timer, isNull);
        final reference = clients.firestore.doc(
          'users/${alice.ownerId}/focusSessions/${entry.value}',
        );
        await expectLater(
          reference.get(const GetOptions(source: Source.server)),
          throwsA(
            isA<FirebaseException>().having(
              (e) => e.code,
              'code',
              'permission-denied',
            ),
          ),
        );
        await expectLater(
          reference.update({
            'durationSeconds': 1,
            'updatedAt': FieldValue.serverTimestamp(),
          }),
          throwsA(
            isA<FirebaseException>().having(
              (e) => e.code,
              'code',
              'permission-denied',
            ),
          ),
        );
      }
      expect(tester.takeException(), isNull);
    },
  );
}
