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
  setUp(() {
    repository = MemoryDefaultModeRepository()..owner = 'alice';
    model = DefaultModeViewModel(repository);
  });
  tearDown(() async {
    model.dispose();
    await repository.sessions.close();
  });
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
          ],
          child: TarteebApp(navigation: navigation),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('preview'), findsNothing);
      expect(find.text('Get started'), findsNothing);
      await tapVisible(tester, find.text('Create account'));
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

  testWidgets(
    'no automatic choice; one checked tile and explicit confirmation',
    (tester) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<ModeChoiceTile>(find.byType(ModeChoiceTile))
            .where((tile) => tile.selected),
        isEmpty,
      );
      await tapVisible(tester, find.text('Save default mode'));
      expect(
        find.text('Choose Campus or Personal to continue.'),
        findsOneWidget,
      );
      await tapVisible(tester, find.text('Campus'));
      await tapVisible(tester, find.text('Personal'));
      expect(
        tester
            .widgetList<ModeChoiceTile>(find.byType(ModeChoiceTile))
            .where((tile) => tile.selected)
            .single
            .mode,
        TaskMode.personal,
      );
      expect(repository.writes, 0);
      await tapVisible(tester, find.text('Save default mode'));
      expect(repository.modes['alice'], TaskMode.personal);
    },
  );
  testWidgets(
    'pending save disables choices and duplicate interaction; error permits retry',
    (tester) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Personal'));
      repository.writeGate = Completer<void>();
      repository.failWrite = true;
      await tester.ensureVisible(find.text('Save default mode'));
      await tester.tap(find.text('Save default mode'));
      await tester.pump();
      expect(find.text('Saving your choice'), findsOneWidget);
      expect(
        tester
            .widgetList<ModeChoiceTile>(find.byType(ModeChoiceTile))
            .every((tile) => tile.onTap == null),
        isTrue,
      );
      expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isFalse);
      await model.save();
      expect(repository.writes, 1);
      repository.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Your choice could not be confirmed'),
        findsOneWidget,
      );
      expect(model.state.selected, TaskMode.personal);
      repository.failWrite = false;
      await tapVisible(tester, find.text('Save default mode'));
      expect(repository.modes['alice'], TaskMode.personal);
    },
  );
  testWidgets('load failure hides choices and offers retry and sign out', (
    tester,
  ) async {
    repository.failRead = true;
    await model.load();
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.byType(ModeChoiceTile), findsNothing);
    expect(find.text('Sign out'), findsOneWidget);
    repository.failRead = false;
    await tapVisible(tester, find.text('Retry loading'));
    expect(find.byType(ModeChoiceTile), findsNWidgets(2));
  });
  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('compact $theme layout supports large text and errors', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(screen(theme: theme, scale: 3));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Save default mode'));
      expect(tester.takeException(), isNull);
      await tapVisible(tester, find.text('Personal'));
      await tapVisible(tester, find.text('Save default mode'));
      expect(repository.modes['alice'], TaskMode.personal);
    });
  }

  for (final mode in TaskMode.values) {
    testWidgets(
      '$mode selection guards routes then opens matching dashboard despite shared device history',
      (tester) async {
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
            ],
            child: TarteebApp(
              navigation: navigation,
              initialLocation: '/campus/tasks',
            ),
          ),
        );
        await tester.pumpAndSettle();
        final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
        expect(
          router.routeInformationProvider.value.uri.path,
          '/onboarding/mode',
        );
        expect(find.text('Choose your default mode'), findsOneWidget);
        router.go('/personal');
        await tester.pumpAndSettle();
        expect(
          router.routeInformationProvider.value.uri.path,
          '/onboarding/mode',
        );
        await tapVisible(
          tester,
          find.text(mode == TaskMode.campus ? 'Campus' : 'Personal'),
        );
        await tapVisible(tester, find.text('Save default mode'));
        expect(router.routeInformationProvider.value.uri.path, '/${mode.name}');
        expect(modes.modes[accounts.readyOwnerId], mode);
        router.go('/');
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, '/${mode.name}');
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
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
