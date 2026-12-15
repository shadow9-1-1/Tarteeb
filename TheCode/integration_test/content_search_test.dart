import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import 'package:tarteeb/features/shared/search/domain/content_query.dart';
import 'package:tarteeb/features/shared/search/application/content_search_view_model.dart';
import 'package:tarteeb/features/shared/search/presentation/content_search_screen.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/presentation/task_detail_screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S16 persisted filters, navigation, reload and owner isolation',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator) {
        throw StateError(
          'Search integration requires local Firebase emulators.',
        );
      }
      final clients = (await initializeFirebase(firebase))!;
      const password = 'Emulator-search-123!';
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
        final email = 'search-$name-$suffix@example.test';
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
        final deadline = DateTime.now().add(const Duration(seconds: 30));
        while (!ready() && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          ready(),
          isTrue,
          reason:
              'Search did not reach its expected state. Visible text: ${tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).join(' | ')}',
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
        // The filter form fills a phone viewport; reveal the results sliver.
        await tester.ensureVisible(find.text('Refresh results'));
        await tester.pumpAndSettle();
      }

      Future<void> showResult(String title) async {
        final screen = find.byType(ContentSearchScreen);
        final container = ProviderScope.containerOf(tester.element(screen));
        final query = tester.widget<ContentSearchScreen>(screen).query;
        final results = await container.read(
          contentSearchViewModelProvider(query).future,
        );
        expect(results.map((result) => result.title), [title]);
        await tester.ensureVisible(find.text('Refresh results'));
        await tester.pumpAndSettle();
        await waitFor(() => find.text('1 result').evaluate().isNotEmpty);
        await tester.scrollUntilVisible(
          find.text(title),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
      }

      final store = await account('alice');
      for (final mode in TaskMode.values) {
        await store.create(
          DocumentCodecs.tasks,
          TaskDocument(
            metadata: DocumentMetadata(
              id: '${mode.name}-search',
              ownerId: store.ownerId,
            ),
            mode: mode,
            title: '${mode.name} Search fixture',
            notes: 'Owner scoped search',
            priority: TaskPriority.high,
            status: TaskStatus.inProgress,
            dueDate: '2026-12-15',
          ),
        );
      }
      final query = const ContentQuery(
        text: 'SEARCH fixture',
        mode: TaskMode.campus,
        status: TaskStatus.inProgress,
        priority: TaskPriority.high,
        from: '2026-12-15',
        until: '2026-12-15',
      ).location(TaskMode.campus);
      await mount();
      await go(query);
      await showResult('campus Search fixture');
      expect(find.text('personal Search fixture'), findsNothing);
      await tester.tap(find.text('campus Search fixture'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TaskDetailScreen>(find.byType(TaskDetailScreen)).taskId,
        'campus-search',
      );
      router().pop();
      await tester.pumpAndSettle();
      expect(router().routeInformationProvider.value.uri.toString(), query);
      await mount();
      await go(query);
      await showResult('campus Search fixture');
      final saved = (await store.read(DocumentCodecs.tasks, 'campus-search'))!;
      await store.update(
        DocumentCodecs.tasks,
        PlanningDocument.fromFields(saved.metadata, saved.kind, {
          ...saved.fields,
          'status': 'completed',
        }) as TaskDocument,
      );
      await tester.ensureVisible(find.text('Refresh results'));
      await tester.tap(find.text('Refresh results'));
      await tester.pumpAndSettle();
      await waitFor(() => find.text('0 results').evaluate().isNotEmpty);
      await go(
        const ContentQuery(
          text: 'fixture',
          mode: TaskMode.personal,
          status: TaskStatus.inProgress,
        ).location(TaskMode.personal),
      );
      await showResult('personal Search fixture');
      await account('bob');
      await mount();
      await go(const ContentQuery(text: 'fixture').location(TaskMode.campus));
      await waitFor(() => find.text('0 results').evaluate().isNotEmpty);
      expect(find.text('campus Search fixture'), findsNothing);
      expect(find.text('personal Search fixture'), findsNothing);
    },
  );
}
