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
    final context = tester.element(find.text('مرحبًا بك في ترتيب'));
    expect(Directionality.of(context), TextDirection.rtl);
    expect(
      context.displayDate('2026-12-22'),
      MaterialLocalizations.of(context).formatShortDate(DateTime(2026, 12, 22)),
    );
    expect(context.tr('Schedule {0}', ['Campus {0}']), 'جدولة Campus {0}');
    await tapVisible(tester, find.byTooltip('اللغة'));
    await tester.tapAt(tester.getCenter(find.text('English')));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to Tarteeb'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(createApp(config));
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.text('Get started'))),
      TextDirection.ltr,
    );
    await tapVisible(tester, find.byTooltip('Language'));
    await tester.tapAt(tester.getCenter(find.text('System language')));
    await tester.pumpAndSettle();
    expect(find.text('ابدأ الآن'), findsOneWidget);
  });

  testWidgets('RTL mirrors workspace navigation and preserves the task draft', (
    tester,
  ) async {
    await tester.pumpWidget(createApp(config));
    await enterDemo(tester);
    await tapVisible(tester, find.byTooltip('Language'));
    await tester.tapAt(tester.getCenter(find.text('العربية')));
    await tester.pumpAndSettle();
    expect(find.text('يومك الجامعي'), findsOneWidget);
    expect(
      tester.getCenter(find.text('الجامعة')).dx,
      greaterThan(tester.getCenter(find.text('شخصي')).dx),
    );
    await tapVisible(tester, find.text('شخصي'));
    expect(find.text('يومك الشخصي'), findsOneWidget);
    await tapVisible(tester, find.text('المهام الشخصية'));
    await tapVisible(tester, find.text('مهمة جديدة'));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'إنشاء مهمة'));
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
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Create task'));
    expect(find.text('Campus • ملاحظاتي'), findsOneWidget);
    // The list restores its scroll position. The confirmation is at the top.
    await tester.drag(find.text('Personal tasks'), const Offset(0, 480));
    await tester.pumpAndSettle();
    expect(find.text('Task created.'), findsOneWidget);
    await tapVisible(tester, find.byTooltip('Language'));
    await tester.tapAt(tester.getCenter(find.text('العربية')));
    await tester.pumpAndSettle();
    expect(find.text('تم إنشاء المهمة.'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('Campus • ملاحظاتي'),
      find.byType(CustomScrollView),
      const Offset(0, -150),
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
    expect(find.text('Welcome to Tarteeb'), findsOneWidget);
    await tapVisible(tester, find.byTooltip('Language'));
    await tester.tapAt(const Offset(10, 500));
    await tester.pumpAndSettle();
    expect(find.text('العربية'), findsNothing);
    expect(find.text('Welcome to Tarteeb'), findsOneWidget);
  });

  testWidgets(
    'narrow Arabic intro and privacy screen remain usable at large text',
    (tester) async {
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
      await tapVisible(tester, find.text('ابدأ الآن'));
      expect(find.text('خططك من اختيارك.'), findsOneWidget);
      await tapVisible(tester, find.text('اختر مساحتك'));
      expect(find.text('اختر مساحة البداية'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
