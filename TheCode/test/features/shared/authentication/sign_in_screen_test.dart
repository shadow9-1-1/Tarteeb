import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/registration_composition.dart';
import 'package:tarteeb/app/routing/navigation_controller.dart';
import 'package:tarteeb/app/routing/navigation_store.dart';
import 'package:tarteeb/app/routing/registered_auth_session.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/navigation.dart';
import '../../../support/registration_backend.dart';

void main() {
  late MemoryRegistrationBackend backend;
  late AccountRegistrationRepository repository;
  setUp(() {
    backend = MemoryRegistrationBackend()
      ..accounts['alice@example.com'] = ('alice', ' secret ')
      ..accounts['bob@example.com'] = ('bob', 'bob-secret')
      ..profiles.addAll(['alice', 'bob']);
    repository = AccountRegistrationRepository(backend);
  });
  tearDown(() async {
    repository.dispose();
    await backend.changes.close();
  });

  Widget app(NavigationController navigation, {String location = '/sign-in'}) =>
      ProviderScope(
        key: ObjectKey(navigation),
        overrides: [
          registrationRepositoryProvider.overrideWithValue(repository),
          taskRepositoryProvider.overrideWith(composeSessionTaskRepository),
        ],
        child: TarteebApp(navigation: navigation, initialLocation: location),
      );
  NavigationController navigation({MemoryNavigationStore? store}) =>
      testNavigation(auth: RegisteredAuthSession(repository), store: store);
  GoRouter router(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(Scaffold).first));
  Future<void> revealSignOut(WidgetTester tester) async {
    await tapVisible(tester, find.byTooltip('Tools'));
    await tester.scrollUntilVisible(
      find.text('Sign out'),
      350,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> fill(
    WidgetTester tester, {
    String email = 'alice@example.com',
    String password = ' secret ',
  }) async {
    await tester.enterText(find.byType(TextFormField).first, email);
    await tester.enterText(find.byType(TextFormField).last, password);
  }

  testWidgets(
    'invalid form stays public; visibility and keyboard submission work',
    (tester) async {
      await tester.pumpWidget(app(navigation()));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Sign in'));
      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
      expect(backend.signIns, 0);
      await fill(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).obscureText,
        isTrue,
      );
      await tapVisible(tester, find.text('Show password'));
      expect(
        tester.widget<TextField>(find.byType(TextField).last).obscureText,
        isFalse,
      );
      await tester.showKeyboard(find.byType(TextFormField).last);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Task Groups'), findsOneWidget);
    },
  );

  testWidgets('valid credentials open a protected deep link on a new device', (
    tester,
  ) async {
    final store = MemoryNavigationStore();
    final nav = navigation(store: store);
    await tester.pumpWidget(
      app(nav, location: '/sign-in?from=/personal/tasks'),
    );
    await tester.pumpAndSettle();
    await fill(tester);
    await tapVisible(tester, find.text('Sign in'));
    expect(
      router(tester).routeInformationProvider.value.uri.path,
      '/personal/tasks',
    );
    expect(nav.auth.isAuthenticated, isTrue);
    expect(store.snapshot.onboarded, isTrue);
    expect(find.text('Choose your starting space'), findsNothing);
  });

  testWidgets(
    'wrong password is recoverable and duplicate submits are disabled',
    (tester) async {
      await tester.pumpWidget(app(navigation()));
      await tester.pumpAndSettle();
      await fill(tester, password: 'wrong');
      await tapVisible(tester, find.text('Sign in'));
      expect(
        find.text('Email or password is incorrect. Please try again.'),
        findsOneWidget,
      );
      backend.signInGate = Completer<void>();
      await fill(tester);
      await tester.ensureVisible(find.text('Sign in'));
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      expect(find.text('Signing in'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(find.text('Task Groups'), findsNothing);
      backend.signInGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Task Groups'), findsOneWidget);
      expect(backend.signIns, 2);
    },
  );

  testWidgets(
    'logout removes planner data and blocks back and protected deep links',
    (tester) async {
      final nav = navigation();
      await tester.pumpWidget(app(nav));
      await tester.pumpAndSettle();
      await fill(tester);
      await tapVisible(tester, find.text('Sign in'));
      await revealSignOut(tester);
      final routing = router(tester);
      backend.signOutGate = Completer<void>();
      await tester.tap(find.text('Sign out'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Task Groups', skipOffstage: false), findsNothing);
      expect(find.text('Planning', skipOffstage: false), findsNothing);
      expect(nav.auth.isAuthenticated, isFalse);
      expect(find.text('Signing out'), findsOneWidget);
      backend.signOutGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Sign in to Tarteeb'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        isEmpty,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      for (final path in [
        '/campus',
        '/personal/tasks/private-task',
        '/campus/tasks/private-task/edit',
      ]) {
        routing.go(path);
        await tester.pumpAndSettle();
        expect(routing.routeInformationProvider.value.uri.path, '/sign-in');
        expect(find.byTooltip('Sign out'), findsNothing);
      }
      expect(backend.owner, isNull);
    },
  );

  testWidgets('logout failure stays locked and exposes an explicit retry', (
    tester,
  ) async {
    await tester.pumpWidget(app(navigation()));
    await tester.pumpAndSettle();
    await fill(tester);
    await tapVisible(tester, find.text('Sign in'));
    backend.signOutError = StateError('private SDK text');
    await revealSignOut(tester);
    await tapVisible(tester, find.text('Sign out'));
    expect(find.text('Retry sign out'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Task Groups', skipOffstage: false), findsNothing);
    expect(find.textContaining('private SDK text'), findsNothing);
    backend.signOutError = null;
    await tapVisible(tester, find.text('Retry sign out'));
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(backend.owner, isNull);
  });

  testWidgets(
    'profile failure can be retried or signed out without another login',
    (tester) async {
      backend.profiles.remove('alice');
      backend.failProfile = true;
      await tester.pumpWidget(app(navigation()));
      await tester.pumpAndSettle();
      await fill(tester);
      await tapVisible(tester, find.text('Sign in'));
      expect(find.text('Retry profile'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      backend.failProfile = false;
      await tapVisible(tester, find.text('Retry profile'));
      expect(find.text('Task Groups'), findsOneWidget);
      expect(backend.signIns, 1);
    },
  );

  testWidgets('account switch never inherits temporary task data', (
    tester,
  ) async {
    await tester.pumpWidget(app(navigation()));
    await tester.pumpAndSettle();
    await fill(tester);
    await tapVisible(tester, find.text('Sign in'));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await container
        .read(taskRepositoryProvider)
        .createTask(mode: TaskMode.personal, title: 'Private Alice note');
    await revealSignOut(tester);
    await tapVisible(tester, find.text('Sign out'));
    await fill(tester, email: 'bob@example.com', password: 'bob-secret');
    await tapVisible(tester, find.text('Sign in'));
    expect(repository.readyOwnerId, 'bob');
    expect(
      await container
          .read(taskRepositoryProvider)
          .fetchTasks(TaskMode.personal),
      isEmpty,
    );
    expect(find.text('Private Alice note', skipOffstage: false), findsNothing);
  });

  testWidgets(
    'restoration opens the unified planner but logout survives app recreation',
    (tester) async {
      final store = MemoryNavigationStore(
        const NavigationSnapshot(onboarded: true, location: '/personal'),
      );
      backend.changeOwner('alice');
      await tester.pumpWidget(app(navigation(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('Task Groups'), findsOneWidget);
      await revealSignOut(tester);
      await tapVisible(tester, find.text('Sign out'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        app(navigation(store: store), location: '/personal'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in to Tarteeb'), findsOneWidget);
      expect(find.text('Task Groups', skipOffstage: false), findsNothing);
    },
  );

  testWidgets('session expiry drops protected UI', (tester) async {
    await tester.pumpWidget(app(navigation()));
    await tester.pumpAndSettle();
    await fill(tester);
    await tapVisible(tester, find.text('Sign in'));
    backend.changeOwner(null);
    await tester.pumpAndSettle();
    expect(find.text('Sign in to Tarteeb'), findsOneWidget);
    expect(find.text('Task Groups', skipOffstage: false), findsNothing);
  });

  testWidgets('small viewport and 3x text can show validation errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(app(navigation()));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Sign in'));
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Arabic sign-in actions and spoken errors at 2x in dark mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    tester.platformDispatcher.localesTestValue = const [Locale('ar')];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(app(navigation()));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('إظهار كلمة المرور'));
    expect(find.text('إخفاء كلمة المرور'), findsOneWidget);
    await tapVisible(tester, find.text('تسجيل الدخول'));
    await tester.ensureVisible(find.text('أدخل كلمة المرور.'));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('كلمة المرور: أدخل كلمة المرور')),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    expect(backend.signIns, 0);
    expect(tester.takeException(), isNull);
  });
}
