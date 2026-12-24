import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/routing/navigation_controller.dart';
import 'package:tarteeb/app/routing/navigation_store.dart';
import 'package:tarteeb/app/routing/registered_auth_session.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/onboarding/application/default_mode_view_model.dart';
import 'package:tarteeb/features/onboarding/presentation/default_mode_screen.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/default_mode_repository.dart';
import '../../support/navigation.dart';
import '../../support/registration_backend.dart';

void main() {
  late MemoryDefaultModeRepository repository;
  late DefaultModeViewModel model;
  void prepareSetup() {
    repository = MemoryDefaultModeRepository();
    model = DefaultModeViewModel(repository);
    addTearDown(() async {
      model.dispose();
      await repository.sessions.close();
    });
  }

  testWidgets(
    'live onboarding opens real forms and blocks stale preview links',
    (tester) async {
      final backend = MemoryRegistrationBackend();
      final accounts = AccountRegistrationRepository(backend);
      final modes = MemoryDefaultModeRepository(accounts: accounts);
      final auth = RegisteredAuthSession(accounts);
      final navigation = NavigationController(
        auth: auth,
        store: MemoryNavigationStore(),
        defaultMode: DefaultModeViewModel(modes),
      );
      addTearDown(() async {
        navigation.dispose();
        auth.dispose();
        accounts.dispose();
        await backend.changes.close();
        await modes.sessions.close();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            registrationRepositoryProvider.overrideWithValue(accounts),
            taskRepositoryProvider.overrideWithValue(
              InMemoryTaskRepository([]),
            ),
          ],
          child: TarteebApp(navigation: navigation),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('preview'), findsNothing);
      expect(find.text('Get started'), findsNothing);
      await tapVisible(tester, find.text('Let’s Start'));
      expect(find.byType(TextFormField), findsNWidgets(2));
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      for (final path in [
        '/preview/personal',
        '/preview/campus',
        '/onboarding/mode',
        '/onboarding/privacy',
      ]) {
        router.go(path);
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, '/sign-in');
        expect(find.byType(TextFormField), findsNWidgets(2));
        expect(find.textContaining('preview'), findsNothing);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  Widget screen({ThemeMode theme = ThemeMode.light, double scale = 1}) =>
      MaterialApp(
        themeMode: theme,
        darkTheme: ThemeData.dark(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: DefaultModeScreen(model: model, onSignOut: () {}),
        ),
      );

  testWidgets('pending setup waits without asking for a workspace', (
    tester,
  ) async {
    prepareSetup();
    repository.writeGate = Completer<void>();
    repository.changeOwner('new');
    await tester.pumpWidget(screen());
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Campus'), findsNothing);
    expect(find.text('Personal'), findsNothing);
    repository.writeGate!.complete();
    await tester.pump();
    expect(repository.modes['new'], TaskMode.personal);
  });
  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('setup failure offers retry and sign out on compact $theme', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      prepareSetup();
      repository.failRead = true;
      repository.changeOwner('new');
      await tester.pumpWidget(screen(theme: theme, scale: 2));
      await tester.pumpAndSettle();
      expect(find.text('Sign out'), findsOneWidget);
      repository.failRead = false;
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();
      expect(model.state.ready, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
  for (final mode in TaskMode.values) {
    testWidgets('legacy $mode links open unified tasks after automatic setup', (
      tester,
    ) async {
      final backend = MemoryRegistrationBackend();
      final accounts = AccountRegistrationRepository(backend);
      await accounts.register(email: 'a@example.test', password: 'secret');
      final modes = MemoryDefaultModeRepository(accounts: accounts);
      final auth = RegisteredAuthSession(accounts);
      final navigation = NavigationController(
        auth: auth,
        store: MemoryNavigationStore(
          const NavigationSnapshot(
            onboarded: true,
            location: '/personal/tasks',
          ),
        ),
        defaultMode: DefaultModeViewModel(modes),
      );
      addTearDown(() async {
        navigation.dispose();
        auth.dispose();
        accounts.dispose();
        await backend.changes.close();
        await modes.sessions.close();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            registrationRepositoryProvider.overrideWithValue(accounts),
            taskRepositoryProvider.overrideWithValue(
              InMemoryTaskRepository([]),
            ),
          ],
          child: TarteebApp(
            navigation: navigation,
            initialLocation: '/${mode.name}/tasks',
          ),
        ),
      );
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      expect(
        router.routeInformationProvider.value.uri.path,
        '/${mode.name}/tasks',
      );
      expect(find.text('Today’s Tasks'), findsOneWidget);
      expect(modes.modes[accounts.readyOwnerId], TaskMode.personal);
      router.go('/');
      await tester.pumpAndSettle();
      expect(find.text('Task Groups'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets(
    'returning profile honors deep links and logout remembers entry without copying the default',
    (tester) async {
      final backend = MemoryRegistrationBackend();
      final accounts = AccountRegistrationRepository(backend);
      await accounts.register(email: 'a@example.test', password: 'secret');
      final modes = MemoryDefaultModeRepository(accounts: accounts)
        ..modes[accounts.readyOwnerId!] = TaskMode.personal;
      final auth = RegisteredAuthSession(accounts);
      final store = MemoryNavigationStore();
      final navigation = NavigationController(
        auth: auth,
        store: store,
        defaultMode: DefaultModeViewModel(modes),
      );
      addTearDown(() async {
        navigation.dispose();
        auth.dispose();
        accounts.dispose();
        await backend.changes.close();
        await modes.sessions.close();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            registrationRepositoryProvider.overrideWithValue(accounts),
            taskRepositoryProvider.overrideWithValue(
              InMemoryTaskRepository([]),
            ),
          ],
          child: TarteebApp(
            navigation: navigation,
            initialLocation: '/personal/tasks',
          ),
        ),
      );
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      expect(router.routeInformationProvider.value.uri.path, '/personal/tasks');
      expect(modes.writes, 0);
      expect(store.snapshot.onboarded, isTrue);
      expect(store.snapshot.location, '/campus');
      await navigation.signOut();
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/sign-in');
      expect(find.byTooltip('Sign out'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
