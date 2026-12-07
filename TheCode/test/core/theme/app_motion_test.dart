import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/theme/app_motion.dart';
import 'package:tarteeb/core/theme/app_theme.dart';
import 'package:tarteeb/core/widgets/app_success_banner.dart';

void main() {
  Widget frame(Widget child, {bool reduced = false}) => MaterialApp(
    theme: AppTheme.light,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets('feedback fades once without shifting or duplicating content', (
    tester,
  ) async {
    await tester.pumpWidget(
      frame(const AppSuccessBanner(message: 'Task completed.')),
    );
    final content = find.text('Task completed.');
    final bounds = tester.getRect(content);
    final fade = find.descendant(
      of: find.byType(AppFadeIn),
      matching: find.byType(FadeTransition),
    );
    expect(tester.widget<FadeTransition>(fade).opacity.value, 0);
    await tester.pump(const Duration(milliseconds: 80));
    expect(
      tester.widget<FadeTransition>(fade).opacity.value,
      inExclusiveRange(0, 1),
    );
    expect(tester.getRect(content), bounds);
    await tester.pumpAndSettle();
    expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
    await tester.pumpWidget(
      frame(const AppSuccessBanner(message: 'Task completed.')),
    );
    expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
    expect(content, findsOneWidget);
    expect(tester.getRect(content), bounds);
  });

  testWidgets('reduced motion is immediate and stops an in-flight fade', (
    tester,
  ) async {
    const banner = AppSuccessBanner(message: 'Task completed.');
    await tester.pumpWidget(frame(banner));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpWidget(frame(banner, reduced: true));
    final fade = find.descendant(
      of: find.byType(AppFadeIn),
      matching: find.byType(FadeTransition),
    );
    expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
    expect(
      tester.widget<FadeTransition>(fade).opacity.status,
      AnimationStatus.completed,
    );
    await tester.pumpWidget(
      frame(const AppSuccessBanner(message: 'Task reopened.'), reduced: true),
    );
    expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
    expect(find.text('Task completed.'), findsNothing);
  });

  testWidgets('navigation fade preserves the same child state and geometry', (
    tester,
  ) async {
    final field = TextEditingController();
    addTearDown(field.dispose);
    Widget pane(int index) => frame(
      AppFadeIn(
        trigger: index,
        animateOnMount: false,
        duration: AppMotion.navigation,
        child: SizedBox(width: 200, child: TextField(controller: field)),
      ),
    );
    await tester.pumpWidget(pane(0));
    await tester.enterText(find.byType(TextField), 'Retained draft');
    final before = tester.state(find.byType(TextField));
    final bounds = tester.getRect(find.byType(TextField));
    await tester.pumpWidget(pane(1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.state(find.byType(TextField)), same(before));
    expect(field.text, 'Retained draft');
    expect(tester.getRect(find.byType(TextField)), bounds);
    await tester.pumpAndSettle();
  });

  for (final reduced in [false, true]) {
    testWidgets('page transition respects reduced motion=$reduced', (
      tester,
    ) async {
      await tester.pumpWidget(
        frame(
          Builder(
            builder: (context) {
              return const AppPageTransitionsBuilder().buildTransitions<void>(
                MaterialPageRoute<void>(builder: (_) => const SizedBox()),
                context,
                const AlwaysStoppedAnimation(0.5),
                const AlwaysStoppedAnimation(0),
                const Text('Destination'),
              );
            },
          ),
          reduced: reduced,
        ),
      );
      // The app's root route is already settled; inspect only the half-finished
      // transition supplied above, not MaterialApp's own initial route.
      final fades = find.byWidgetPredicate(
        (widget) =>
            widget is FadeTransition &&
            widget.opacity.value > 0 &&
            widget.opacity.value < 1,
      );
      expect(fades, reduced ? findsNothing : findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
