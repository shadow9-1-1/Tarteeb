import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/core/l10n/app_strings.dart';

import 'navigation.dart';

/// Exercises the same routes and actual taps in widget tests and on Android.
Future<void> checkPriorityControls(
  WidgetTester tester, {
  required bool arabic,
  required Brightness brightness,
  required double minimumScale,
}) async {
  mockNavigationPreferences();
  await tester.pumpWidget(
    createApp(
      const AppConfig(AppEnvironment.development),
      navigation: await readyNavigation(),
      dashboardClock: () => DateTime.utc(2026, 11, 1, 6, 5),
    ),
  );
  await tester.pumpAndSettle();
  BuildContext screen() => tester.element(find.byType(Scaffold).first);
  final router = GoRouter.of(screen());
  router.go('/personal/tools');
  await tester.pumpAndSettle();
  if (Localizations.localeOf(screen()).languageCode != (arabic ? 'ar' : 'en')) {
    await tester.tap(find.byTooltip(screen().tr('Language')));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.text(arabic ? 'العربية' : 'English')),
    );
    await tester.pumpAndSettle();
  }
  expect(
    Directionality.of(screen()),
    arabic ? TextDirection.rtl : TextDirection.ltr,
  );
  expect(Theme.of(screen()).brightness, brightness);
  expect(
    MediaQuery.textScalerOf(screen()).scale(14),
    greaterThanOrEqualTo(14 * minimumScale),
  );

  Future<void> guidelines() async {
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  }

  Future<void> action(String label, {bool tap = true}) async {
    final button = find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
    );
    if (button.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        button,
        180,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    expect(button, findsOneWidget, reason: label);
    await Scrollable.ensureVisible(tester.element(button), alignment: 0.5);
    await tester.pumpAndSettle();
    final bounds = tester.getRect(button);
    final viewport = tester
        .getRect(find.byType(CustomScrollView).first)
        .inflate(0.1);
    expect(
      viewport.contains(bounds.topLeft) &&
          viewport.contains(bounds.bottomRight),
      isTrue,
      reason: '$label: $bounds outside $viewport',
    );
    expect(
      bounds.shortestSide,
      greaterThanOrEqualTo(kMinInteractiveDimension),
      reason: label,
    );
    expect(button.hitTestable(), findsOneWidget, reason: label);
    final text = find.descendant(of: button, matching: find.text(label));
    final paragraph = tester.renderObject<RenderParagraph>(text);
    expect(paragraph.didExceedMaxLines, isFalse, reason: label);
    final labelBounds = tester.getRect(text);
    expect(
      bounds.inflate(0.1).contains(labelBounds.topLeft),
      isTrue,
      reason: label,
    );
    expect(
      bounds.inflate(0.1).contains(labelBounds.bottomRight),
      isTrue,
      reason: label,
    );
    final data = tester.getSemantics(button).getSemanticsData();
    expect(data.label, contains(label));
    expect(data.hasAction(SemanticsAction.tap), isTrue, reason: label);
    await guidelines();
    if (tap) {
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
  }

  Future<void> open(String path) async {
    router.go(path);
    await tester.pumpAndSettle();
    await guidelines();
  }

  for (final key in ['Language', 'Tasks', 'Add', 'Tools', 'Home', 'Projects']) {
    final icon = find.byTooltip(screen().tr(key));
    expect(icon.hitTestable(), findsOneWidget);
    final target = find.ancestor(of: icon, matching: find.byType(IconButton));
    expect(
      tester.getSize(target).shortestSide,
      greaterThanOrEqualTo(48),
      reason: key,
    );
  }
  await open(arabic ? '/personal/tasks' : '/campus/tasks');
  await tapVisible(tester, find.byTooltip(screen().tr('Add')));
  await tapVisible(
    tester,
    find.widgetWithText(ListTile, screen().tr('Add Task')),
  );
  await action(
    arabic ? 'اختيار تاريخ الاستحقاق' : 'Choose due date',
    tap: false,
  );
  await action(arabic ? 'إلغاء' : 'Cancel', tap: false);
  final title = find.byType(TextFormField).first;
  await tester.ensureVisible(title);
  await tester.pumpAndSettle();
  await tester.enterText(title, 'Campus • ملاحظاتي');
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await action(arabic ? 'إنشاء مهمة' : 'Create task');
  expect(router.routeInformationProvider.value.uri.path, endsWith('/tasks'));

  await open('/campus/calendar');
  await action(arabic ? 'الانتقال إلى تاريخ' : 'Go to date', tap: false);
  await action(arabic ? 'اليوم' : 'Today');
  await open('/campus/focus');
  await action(arabic ? 'بدء التركيز' : 'Start focus');
  expect(
    find.text(arabic ? 'المؤقت يعمل · تركيز' : 'Focus running'),
    findsOneWidget,
  );
  await action(arabic ? 'إيقاف مؤقت' : 'Pause');
  expect(
    find.text(arabic ? 'المؤقت متوقف مؤقتًا · تركيز' : 'Focus paused'),
    findsOneWidget,
  );
  await action(arabic ? 'استئناف' : 'Resume');
  await action(arabic ? 'إنهاء' : 'Finish');
  expect(
    find.text(arabic ? 'انتهى المؤقت · تركيز' : 'Focus finished'),
    findsOneWidget,
  );
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}
