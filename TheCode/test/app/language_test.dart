import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/core/l10n/app_strings.dart';

import '../support/navigation.dart';

void main() {
  const config = AppConfig(AppEnvironment.development);
  setUp(mockNavigationPreferences);

  testWidgets('Arabic device, English override, restart and system reset', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('ar', 'EG')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(createApp(config));
    await tester.pumpAndSettle();
    final context = tester.element(find.text('لنبدأ'));
    expect(Directionality.of(context), TextDirection.rtl);
    expect(
      context.displayDate('2026-12-22'),
      MaterialLocalizations.of(context).formatShortDate(DateTime(2026, 12, 22)),
    );
    expect(context.tr('Schedule {0}', ['Campus {0}']), 'جدولة Campus {0}');
    await tapVisible(tester, find.byTooltip('اللغة'));
    await tester.tapAt(tester.getCenter(find.text('English')));
    await tester.pumpAndSettle();
    expect(find.text('Let’s Start'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(createApp(config));
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.text('Let’s Start'))),
      TextDirection.ltr,
    );
    await tapVisible(tester, find.byTooltip('Language'));
    await tester.tapAt(tester.getCenter(find.text('System language')));
    await tester.pumpAndSettle();
    expect(find.text('لنبدأ'), findsOneWidget);
  });

  testWidgets('RTL mirrors workspace navigation and preserves the task draft', (
    tester,
  ) async {
    await tester.pumpWidget(createApp(config));
    await enterDemo(tester);
    await tapVisible(tester, find.byTooltip('Tools'));
    await tapVisible(tester, find.byTooltip('Language'));
    await tester.tapAt(tester.getCenter(find.text('العربية')));
    await tester.pumpAndSettle();
    expect(find.text('التخطيط'), findsOneWidget);
    expect(
      tester.getCenter(find.byTooltip('الرئيسية')).dx,
      greaterThan(tester.getCenter(find.byTooltip('الأدوات')).dx),
    );
    await tapVisible(tester, find.byTooltip('إضافة'));
    await tapVisible(tester, find.widgetWithText(ListTile, 'إضافة مهمة'));
    await tapVisible(tester, find.byTooltip('إنشاء مهمة'));
    expect(find.text('أدخل عنوان المهمة.'), findsOneWidget);
    final title = find.byType(TextFormField).first;
    await tester.enterText(title, 'Campus • ملاحظاتي');
    await tapVisible(tester, find.byTooltip('اللغة'));
    await tester.tapAt(tester.getCenter(find.text('English')));
    await tester.pumpAndSettle();
    expect(find.text('Task title'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(title).controller!.text,
      'Campus • ملاحظاتي',
    );
    expect(Directionality.of(tester.element(title)), TextDirection.ltr);
    await tapVisible(tester, find.byTooltip('Create task'));
    expect(find.text('Task created.'), findsOneWidget);
    await tapVisible(tester, find.byTooltip('Tools'));
    await tapVisible(tester, find.byTooltip('Language'));
    await tester.tapAt(tester.getCenter(find.text('العربية')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byTooltip('المهام'));
    await tester.scrollUntilVisible(
      find.text('Campus • ملاحظاتي'),
      180,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Campus • ملاحظاتي'), findsOneWidget);
  });

  testWidgets('unsupported device language falls back to English', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(createApp(config));
    await tester.pumpAndSettle();
    expect(find.text('Let’s Start'), findsOneWidget);
    await tapVisible(tester, find.byTooltip('Language'));
    await tester.tapAt(const Offset(10, 500));
    await tester.pumpAndSettle();
    expect(find.text('العربية'), findsNothing);
    expect(find.text('Let’s Start'), findsOneWidget);
  });

  testWidgets('narrow Arabic intro and planner remain usable at large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(createApp(config));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byTooltip('Language'));
    await tester.tapAt(tester.getCenter(find.text('العربية')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('لنبدأ'));
    expect(find.text('عرض المهام'), findsOneWidget);
    await tapVisible(tester, find.text('عرض المهام'));
    expect(find.byTooltip('الأدوات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
