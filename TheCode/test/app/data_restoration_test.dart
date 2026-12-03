import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/app/routing/navigation_controller.dart';
import 'package:tarteeb/app/routing/navigation_store.dart';
import 'package:tarteeb/app/routing/registered_auth_session.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/planning/application/planning_session.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../support/navigation.dart';
import '../support/registration_backend.dart';
import '../support/task_repository.dart';

class RestoredTasks extends ReadOnlyTaskRepository {
  RestoredTasks(this.load);
  final Future<List<Task>> Function(TaskMode) load;
  @override
  Future<List<Task>> fetchTasks(TaskMode mode) => load(mode);
}

void main() {
  testWidgets(
    'logout/login restores records with loading and retry, never a stale account list',
    (tester) async {
      final backend = MemoryRegistrationBackend();
      final accounts = AccountRegistrationRepository(backend);
      await accounts.register(email: 'alice@example.test', password: 'secret');
      final alice = accounts.readyOwnerId!;
      final auth = RegisteredAuthSession(accounts);
      final navigation = NavigationController(
        auth: auth,
        store: MemoryNavigationStore(const NavigationSnapshot(onboarded: true)),
      );
      Completer<void>? readGate;
      var fail = false;
      final data = <String, List<Task>>{
        alice: [
          const Task(
            id: 'a',
            title: 'Saved Alice record',
            mode: TaskMode.campus,
          ),
        ],
      };
      addTearDown(() async {
        navigation.dispose();
        auth.dispose();
        accounts.dispose();
        await backend.changes.close();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            registrationRepositoryProvider.overrideWithValue(accounts),
            taskRepositoryProvider.overrideWith((ref) {
              final session = ref.watch(planningSessionProvider);
              return RestoredTasks((mode) async {
                await readGate?.future;
                if (!session.active) {
                  throw const RepositoryFailure(FailureKind.unauthenticated);
                }
                if (fail) throw const RepositoryFailure(FailureKind.network);
                return [
                  ...?data[session.ownerId]?.where((t) => t.mode == mode),
                ];
              });
            }),
          ],
          child: TarteebApp(
            navigation: navigation,
            registrationRepository: accounts,
            initialLocation: '/campus/tasks',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saved Alice record'), findsOneWidget);
      final router =
          tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
              as GoRouter;
      // Leave an old read outstanding across logout and another owner's login.
      readGate = Completer<void>();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      container.invalidate(tasksProvider(TaskMode.campus));
      await tester.pump();
      await accounts.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Saved Alice record'), findsNothing);
      await accounts.register(email: 'bob@example.test', password: 'secret');
      router.go('/campus/tasks');
      await tester.pump();
      readGate.complete();
      readGate = null;
      await tester.pumpAndSettle();
      expect(find.text('Saved Alice record'), findsNothing);
      expect(
        find.text('No tasks yet. Your plans will appear here.'),
        findsOneWidget,
      );
      await accounts.signOut();
      await accounts.signIn(email: 'alice@example.test', password: 'secret');
      fail = true;
      router.go('/campus/tasks');
      await tester.pumpAndSettle();
      expect(find.textContaining('Cannot reach the service'), findsOneWidget);
      expect(
        find.text('No tasks yet. Your plans will appear here.'),
        findsNothing,
      );
      fail = false;
      readGate = Completer<void>();
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(find.text('Loading tasks'), findsOneWidget);
      readGate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Saved Alice record'), findsOneWidget);
      expect(data[alice], hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
