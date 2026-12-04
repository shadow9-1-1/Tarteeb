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
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/personal/application/personal_focus_providers.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/dashboard/presentation/mode_dashboard_screen.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P13 task focus survives navigation/reload and saves private elapsed history',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Habit tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      var now = DateTime.utc(2026, 12, 4, 21, 59, 30);
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Habit-schedule-123!';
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
        final email = 'personal-focus-$name-$suffix@example.test';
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
            defaultMode: TaskMode.personal,
            defaultModeSelected: true,
          ),
        );
        return store;
      }

      final store = await account('alice');
      Future<void> waitFor(Finder finder) async {
        final deadline = DateTime.now().add(const Duration(seconds: 20));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          finder,
          findsWidgets,
          reason: tester
              .widgetList<Text>(find.byType(Text))
              .map((text) => text.data)
              .join(' | '),
        );
        await tester.pumpAndSettle();
      }

      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          createApp(appConfig, firebase: clients, dashboardClock: () => now),
        );
        await tester.pumpAndSettle();
      }

      Future<void> go(String path) async {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
        await tester.pumpAndSettle();
      }

      Future<void> reveal(Finder finder) async {
        await tester.pumpAndSettle();
        if (finder.evaluate().isEmpty) {
          final scroll = find
              .descendant(
                of: find.byType(CustomScrollView).last,
                matching: find.byType(Scrollable),
              )
              .first;
          tester.state<ScrollableState>(scroll).position.jumpTo(0);
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            finder,
            250,
            scrollable: scroll,
            duration: const Duration(milliseconds: 200),
            maxScrolls: 30,
          );
        }
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        await reveal(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: DocumentMetadata(
            id: 'reading-task',
            ownerId: store.ownerId,
          ),
          mode: TaskMode.personal,
          title: 'Read a chapter',
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: DocumentMetadata(id: 'campus-task', ownerId: store.ownerId),
          mode: TaskMode.campus,
          title: 'Campus assignment',
        ),
      );
      await mount();
      await go('/personal/tasks/reading-task');
      await waitFor(find.text('Focus on this task'));
      await tap(find.text('Focus on this task'));
      await waitFor(find.text('Read a chapter'));
      FocusTimerViewModel timerModel() =>
          ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
              .read(focusTimerViewModelProvider)!;
      expect(timerModel().state.timer, isNull);
      await tap(find.text('Start focus'));
      await waitFor(find.text('Linked task: Read a chapter'));
      final sessionId = timerModel().state.timer!.taskLink!.sessionId;
      now = now.add(const Duration(seconds: 30));
      timerModel().refresh();
      await tap(find.text('Pause'));
      await waitFor(find.text('Focus paused'));
      await go('/personal');
      await go('/personal/focus');
      await waitFor(find.text('Focus paused'));
      now = now.add(const Duration(minutes: 10));
      await mount();
      await go('/personal/focus');
      await waitFor(find.text('Focus paused'));
      expect(timerModel().state.timer!.taskLink!.sessionId, sessionId);
      expect(
        timerModel().state.timer!.remainingMilliseconds,
        25 * 60000 - 30000,
      );
      await tap(find.text('Resume'));
      await waitFor(find.text('Focus running'));
      now = now.add(const Duration(seconds: 40));
      timerModel().refresh();
      await tap(find.text('Finish'));
      await waitFor(find.text('Focus session saved.'));
      var sessions = await store.list(DocumentCodecs.focus, TaskMode.personal);
      expect(sessions.length, 1);
      expect(sessions.single.metadata.id, sessionId);
      expect(sessions.single.taskId, 'reading-task');
      expect(sessions.single.durationSeconds, 70);
      expect(
        sessions.single.endedAt.difference(sessions.single.startedAt).inSeconds,
        670,
      );
      // Replay the durable pending receipt after a simulated lost acknowledgement.
      final json = timerModel().state.timer!.toJson();
      json['taskSession'] = {
        ...(json['taskSession']! as Map<String, Object?>),
        'recorded': false,
      };
      final pending = FocusTimer.fromJson(json);
      final actions = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      ).read(personalFocusActionsProvider);
      await actions.save(pending);
      expect(
        (await store.list(DocumentCodecs.focus, TaskMode.personal)).length,
        1,
      );
      await mount();
      await go('/personal/focus');
      await reveal(find.text('Saved task focus sessions'));
      // The history is a lower sliver; scroll to its task shortcut.
      await tap(find.text('Open linked task'));
      await waitFor(find.text('Read a chapter'));
      await go('/personal');
      await waitFor(find.text('Focus minutes today'));
      final count = find.byWidgetPredicate(
        (widget) =>
            widget is DashboardCountCard &&
            widget.label == 'Focus minutes today',
      );
      expect(tester.widget<DashboardCountCard>(count).count, 1);
      await go('/campus/focus');
      expect(find.text('Linked task: Read a chapter'), findsNothing);
      expect(find.text('Saved task focus sessions'), findsNothing);
      await tap(find.text('Start focus'));
      await waitFor(find.text('Focus running'));
      expect(timerModel().state.timer!.mode, TaskMode.campus);
      expect(timerModel().state.timer!.taskLink, isNull);
      await tap(find.text('Finish'));
      expect(await store.list(DocumentCodecs.focus, TaskMode.campus), isEmpty);
      final reference = clients.firestore.doc(
        'users/${store.ownerId}/focusSessions/$sessionId',
      );
      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/focus');
      await reveal(find.text('Saved task focus sessions'));
      await waitFor(find.text('No saved task focus sessions yet.'));
      expect(timerModel().state.timer, isNull);
      await expectLater(
        reference.get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()),
      );
      await expectLater(
        actions.save(pending),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.unauthenticated,
          ),
        ),
      );
    },
  );
}
