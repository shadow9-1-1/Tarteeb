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
import 'package:tarteeb/app/home_screen.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/summary/domain/productivity_summary.dart';
import 'package:tarteeb/features/shared/summary/presentation/summary_screen.dart';
import 'package:tarteeb/features/shared/tasks/application/task_actions.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/presentation/task_detail_screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S20 completion dates and focus totals persist, refresh and isolate owners',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError('Summary tests require local Firebase emulators.');
      }
      final clients = (await initializeFirebase(firebase))!;
      const password = 'Emulator-summary-123!';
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
        await clients.auth.signOut();
        final email = 'summary-$name-$suffix@example.test';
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
            defaultModeSelected: true,
          ),
        );
        return store;
      }

      Future<void> waitFor(bool Function() ready) async {
        final deadline = DateTime.now().add(const Duration(seconds: 30));
        while (!ready() && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          ready(),
          isTrue,
          reason: 'Summary did not reach its expected state.',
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

      Future<void> go(String location) async {
        router().go(location);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Refresh summary'));
        await tester.pumpAndSettle();
      }

      Future<void> totals(int tasks, String duration) async {
        bool ready() {
          final metrics = tester.widgetList<SummaryMetric>(
            find.byType(SummaryMetric),
          );
          return metrics.any(
                (m) => m.label == 'Completed tasks' && m.value == '$tasks',
              ) &&
              metrics.any(
                (m) => m.label == 'Recorded focus time' && m.value == duration,
              );
        }

        await tester.ensureVisible(find.text('Refresh summary'));
        await tester.pumpAndSettle();
        await waitFor(ready);
      }

      Future<void> refresh() async {
        await tester.ensureVisible(find.text('Refresh summary'));
        await tester.tap(find.text('Refresh summary'));
        await tester.pumpAndSettle();
      }

      final store = await account('alice');
      final now = DateTime.now().toUtc();
      final range = SummaryRange.lastSevenDays(
        now.add(const Duration(days: 1)),
        'UTC',
      );
      for (final mode in TaskMode.values) {
        await store.create(
          DocumentCodecs.tasks,
          TaskDocument(
            metadata: DocumentMetadata(id: mode.name, ownerId: store.ownerId),
            mode: mode,
            title: '${mode.name} report',
            status: mode == TaskMode.personal
                ? TaskStatus.completed
                : TaskStatus.toDo,
          ),
        );
        await store.create(
          DocumentCodecs.focus,
          FocusDocument(
            metadata: DocumentMetadata(id: mode.name, ownerId: store.ownerId),
            mode: mode,
            taskId: mode.name,
            startedAt: now.subtract(const Duration(minutes: 10)),
            endedAt: now,
            durationSeconds: mode == TaskMode.campus ? 125 : 60,
          ),
        );
      }
      expect(
        (await store.read(DocumentCodecs.tasks, 'personal'))!.completedAt,
        isNotNull,
      );
      await mount();
      await go(range.location(TaskMode.campus));
      await totals(0, '0h 2m 5s');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SummaryScreen)),
      );
      final repository = container.read(taskRepositoryProvider);
      final actions = container.read(taskActionsProvider);
      final original = (await repository.fetchTasks(TaskMode.campus)).single;
      final done = await actions.setStatus(original, TaskStatus.completed);
      expect(done.completedAt, isNotNull);
      await totals(1, '0h 2m 5s');
      final stored = (await store.read(DocumentCodecs.tasks, 'campus'))!;
      expect(stored.completedAt, stored.metadata.updatedAt);
      final edited = await repository.updateTask(
        done.copyWith(title: 'Renamed report'),
      );
      expect(edited.completedAt, done.completedAt);
      expect(
        (await actions.setStatus(edited, TaskStatus.completed)).completedAt,
        done.completedAt,
      );
      final reopened = await actions.setStatus(edited, TaskStatus.inProgress);
      expect(reopened.completedAt, isNull);
      await totals(0, '0h 2m 5s');
      final recompleted = await repository.updateTask(
        reopened.copyWith(status: TaskStatus.completed),
      );
      expect(recompleted.completedAt!.isAfter(done.completedAt!), isTrue);
      final created = await repository.createTask(
        mode: TaskMode.campus,
        title: 'Created completed',
        status: TaskStatus.completed,
      );
      expect(created.completedAt, isNotNull);
      await refresh();
      await totals(2, '0h 2m 5s');
      await tester.scrollUntilVisible(
        find.text('Renamed report'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Renamed report'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TaskDetailScreen>(find.byType(TaskDetailScreen)).taskId,
        'campus',
      );
      router().pop();
      await tester.pumpAndSettle();
      expect(
        router().routeInformationProvider.value.uri.toString(),
        range.location(TaskMode.campus),
      );
      await mount();
      await go(range.location(TaskMode.campus));
      await totals(2, '0h 2m 5s');
      await go(range.location(TaskMode.personal));
      await totals(1, '0h 1m 0s');
      await account('bob');
      await mount();
      await go(range.location(TaskMode.campus));
      await totals(0, '0h 0m 0s');
      expect(find.text('Renamed report'), findsNothing);
    },
  );
}
