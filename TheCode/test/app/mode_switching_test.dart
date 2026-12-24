import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/routing/navigation_controller.dart';
import 'package:tarteeb/app/routing/registered_auth_session.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/onboarding/application/default_mode_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../support/account_settings_repository.dart';
import '../support/default_mode_repository.dart';
import '../support/navigation.dart';
import '../support/registration_backend.dart';

void main() {
  testWidgets(
    'authenticated planner reads both collections without changing profile or session',
    (tester) async {
      final backend = MemoryRegistrationBackend();
      final accounts = AccountRegistrationRepository(backend);
      await accounts.register(email: 'mode@example.test', password: 'secret');
      final uid = accounts.readyOwnerId!;
      final modes = MemoryDefaultModeRepository(accounts: accounts)
        ..modes[uid] = TaskMode.campus;
      final repository = MemoryAccountSettingsRepository(accounts: accounts)
        ..profiles[uid] = {'defaultMode': 'campus'};
      final model = AccountSettingsViewModel(repository);
      final auth = RegisteredAuthSession(accounts);
      final navigation = NavigationController(
        auth: auth,
        store: MemoryNavigationStore(),
        defaultMode: DefaultModeViewModel(modes),
        preferences: model,
      );
      final tasks = InMemoryTaskRepository([
        const Task(
          id: 'campus-only',
          title: 'Campus only record',
          mode: TaskMode.campus,
        ),
        const Task(
          id: 'personal-only',
          title: 'Personal only record',
          mode: TaskMode.personal,
        ),
      ]);
      addTearDown(() async {
        navigation.dispose();
        model.dispose();
        auth.dispose();
        accounts.dispose();
        await backend.changes.close();
        await modes.sessions.close();
        await repository.sessions.close();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [taskRepositoryProvider.overrideWithValue(tasks)],
          child: TarteebApp(
            navigation: navigation,
            initialLocation: '/campus/tasks',
          ),
        ),
      );
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      expect(find.text('Campus only record'), findsOneWidget);
      expect(find.text('Personal only record'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Home').first);
      expect(find.text('Task Groups'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Tasks'));
      expect(router.routeInformationProvider.value.uri.path, '/personal/tasks');
      expect(find.text('Personal only record'), findsOneWidget);
      expect(find.text('Campus only record'), findsOneWidget);
      expect(accounts.readyOwnerId, uid);
      expect(backend.creates, 1);
      expect(backend.signIns, 0);
      expect(backend.signOuts, 0);
      expect(repository.profiles[uid]!['defaultMode'], 'campus');
      expect(repository.writes, 0);
      await openTool(tester, 'Sign out');
      expect(accounts.readyOwnerId, isNull);
      expect(router.routeInformationProvider.value.uri.path, '/sign-in');
      expect(find.text('Campus only record'), findsNothing);
      expect(find.text('Personal only record'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
