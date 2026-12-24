import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/app/routing/navigation_controller.dart';
import 'package:tarteeb/app/routing/auth_session.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_repository.dart';

import '../support/task_repository.dart';

import '../support/navigation.dart';

class _Tasks extends ReadOnlyTaskRepository {
  final calls = <TaskMode>[];
  @override
  Future<List<Task>> fetchTasks(TaskMode mode) async {
    calls.add(mode);
    return [];
  }
}

Widget _app(
  NavigationController navigation, {
  String? location,
  bool demo = true,
  ThemeMode theme = ThemeMode.light,
  TaskRepository? tasks,
}) => ProviderScope(
  key: ObjectKey(navigation),
  overrides: [
    if (tasks != null) taskRepositoryProvider.overrideWithValue(tasks),
  ],
  child: TarteebApp(
    navigation: navigation,
    initialLocation: location,
    demoAccessEnabled: demo,
    themeMode: theme,
  ),
);

void main() {
  for (final path in ['/campus', '/personal']) {
    testWidgets(
      'welcome protects $path and opens one planner with both task sources',
      (tester) async {
        final store = MemoryNavigationStore();
        final auth = TestAuthSession(authenticated: false);
        final tasks = _Tasks();
        final navigation = testNavigation(auth: auth, store: store);
        await tester.pumpWidget(_app(navigation, location: path, tasks: tasks));
        await tester.pumpAndSettle();
        expect(find.text('Let’s Start'), findsOneWidget);
        expect(find.text('Choose your space'), findsNothing);
        expect(tasks.calls, isEmpty);
        expect(auth.isAuthenticated, isFalse);
        expect(store.snapshot.onboarded, isFalse);
        final action = tester
            .getSemantics(find.byType(FilledButton))
            .getSemanticsData();
        expect(action.flagsCollection.isButton, isTrue);
        expect(action.hasAction(SemanticsAction.tap), isTrue);
        await enterDemo(tester);
        expect(store.snapshot.onboarded, isTrue);
        expect(store.snapshot.location, path);
        expect(auth.isAuthenticated, isTrue);
        expect(find.text('View Tasks'), findsOneWidget);
        expect(tasks.calls, unorderedEquals(TaskMode.values));
      },
    );
  }

  testWidgets('account entry links never create a demo session', (
    tester,
  ) async {
    final auth = TestAuthSession(authenticated: false);
    final navigation = testNavigation(
      auth: auth,
      store: MemoryNavigationStore(),
    );
    await tester.pumpWidget(
      _app(navigation, location: '/register', demo: false),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your next chapter starts here'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tapVisible(tester, find.text('Already have an account? Sign in'));
    expect(find.text('Sign in to Tarteeb'), findsOneWidget);
    expect(auth.isAuthenticated, isFalse);
    expect(navigation.onboarded, isFalse);
  });

  testWidgets(
    'retired preview link returns to welcome and setup survives relaunch',
    (tester) async {
      final store = MemoryNavigationStore();
      NavigationController session() => testNavigation(
        auth: TestAuthSession(authenticated: false),
        store: store,
      );
      await tester.pumpWidget(
        _app(session(), location: AppRoutes.campusPreviewPath, tasks: _Tasks()),
      );
      await enterDemo(tester);
      expect(find.text('Task Groups'), findsOneWidget);
      await tester.pumpWidget(_app(session(), tasks: _Tasks()));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to Tarteeb'), findsOneWidget);
      await enterDemo(tester);
      expect(find.text('View Tasks'), findsOneWidget);
    },
  );

  testWidgets('production keeps both protected destinations locked', (
    tester,
  ) async {
    final tasks = _Tasks();
    final navigation = testNavigation(
      auth: SignedOutAuthSession(),
      store: MemoryNavigationStore(),
    );
    await tester.pumpWidget(
      _app(
        navigation,
        demo: false,
        location: AppRoutes.personalPreviewPath,
        tasks: tasks,
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Let’s Start'));
    expect(find.text('Sign in to Tarteeb'), findsOneWidget);
    expect(find.text('Enter demo workspace'), findsNothing);
    final router = GoRouter.of(tester.element(find.byType(Scaffold)));
    for (final path in ['/personal', '/campus']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(find.text('Sign in to Tarteeb'), findsOneWidget);
      expect(find.text('Task Groups'), findsNothing);
      expect(tasks.calls, isEmpty);
    }
  });

  for (final dark in [false, true]) {
    testWidgets(
      '${dark ? 'dark' : 'light'} introduction scales to 3x without text clipping',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 3;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final path in AppRoutes.publicPaths) {
          final navigation = testNavigation(
            auth: TestAuthSession(authenticated: false),
            store: MemoryNavigationStore(),
          );
          await tester.pumpWidget(
            _app(
              navigation,
              location: path,
              theme: dark ? ThemeMode.dark : ThemeMode.light,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: path);
          for (final paragraph in tester.renderObjectList<RenderParagraph>(
            find.byType(RichText),
          )) {
            expect(
              paragraph.didExceedMaxLines,
              isFalse,
              reason: '$path: ${paragraph.text.toPlainText()}',
            );
          }
          final buttons = find.byType(TextButton);
          if (buttons.evaluate().isNotEmpty) {
            await tester.ensureVisible(buttons.last);
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull, reason: path);
        }
      },
    );
  }
}
