import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/shared/holidays/application/holiday_providers.dart';
import 'package:tarteeb/features/shared/holidays/data/nager_holiday_service.dart';
import 'package:tarteeb/features/shared/holidays/presentation/public_holidays_panel.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/holidays.dart';
import '../../../support/navigation.dart';

final countryField = find.byKey(const PageStorageKey('holiday-country'));
final yearField = find.byKey(const PageStorageKey('holiday-year'));

Future<void> mount(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handler, {
  DateTime Function()? clock,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        holidayServiceProvider.overrideWithValue(
          NagerHolidayService(
            clientFactory: () => TrackingHolidayClient(handler),
            clock: clock ?? () => DateTime.utc(2026, 12, 4),
          ),
        ),
        appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 4)),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PublicHolidaysPanel(mode: TaskMode.personal),
          ),
        ),
      ),
    ),
  );
  await tapVisible(tester, find.text('Public holidays'));
}

Future<void> select(WidgetTester tester, String country, String year) async {
  await tester.enterText(countryField, country);
  await tester.enterText(yearField, year);
  await tapVisible(tester, find.text('Show holidays'));
}

void main() {
  testWidgets(
    'no implicit request; invalid input stays inline at narrow large text',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      var calls = 0;
      await mount(tester, (_) async {
        calls++;
        return holidayResponse();
      });
      expect(calls, 0);
      await select(tester, 'USA', '2101');
      expect(
        find.text('Enter a two-letter country code, such as EG or US.'),
        findsOneWidget,
      );
      expect(find.text('Enter a year from 1900 to 2100.'), findsOneWidget);
      expect(calls, 0);
      await select(tester, ' us ', '2026');
      expect(find.text('Public holidays · US · 2026'), findsOneWidget);
      expect(find.textContaining('2026-01-01 — New Year'), findsOneWidget);
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'country/year changes ignore old responses and duplicate pending submits',
    (tester) async {
      final old = Completer<http.Response>();
      var calls = 0;
      await mount(tester, (request) async {
        calls++;
        if (request.url.path.endsWith('/US/2026')) return old.future;
        return holidayResponse([
          holidayJson(country: 'EG', date: '2027-01-07', name: 'Egypt holiday'),
        ]);
      });
      await select(tester, 'US', '2026');
      expect(find.textContaining('Loading holidays'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Create task'),
            )
            .onPressed,
        isNotNull,
      );
      await tapVisible(tester, find.text('Show holidays'));
      expect(calls, 1);
      await select(tester, 'EG', '2027');
      expect(find.textContaining('2027-01-07 — Egypt holiday'), findsOneWidget);
      old.complete(holidayResponse());
      await tester.pumpAndSettle();
      expect(find.textContaining('New Year'), findsNothing);
      expect(find.text('Public holidays · EG · 2027'), findsOneWidget);
    },
  );

  testWidgets(
    'fallback freshness, country isolation and retry recovery are visible',
    (tester) async {
      var fail = false;
      var now = DateTime.utc(2026, 12, 4);
      await mount(tester, (_) async {
        if (fail) throw http.ClientException('Offline');
        return holidayResponse();
      }, clock: () => now);
      await select(tester, 'US', '2026');
      now = now.add(const Duration(days: 7));
      fail = true;
      await tapVisible(tester, find.text('Show holidays'));
      expect(
        find.textContaining(
          'Showing saved dates from 2026-12-04T00:00:00.000Z',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('2026-01-01 — New Year'), findsOneWidget);
      expect(find.textContaining(now.toIso8601String()), findsNothing);
      await select(tester, 'EG', '2026');
      expect(find.textContaining('No saved dates'), findsOneWidget);
      expect(find.textContaining('2026-01-01 — New Year'), findsNothing);
      await select(tester, 'US', '2026');
      fail = false;
      await tapVisible(tester, find.text('Retry holidays'));
      expect(find.textContaining('Provider dates retrieved'), findsOneWidget);
      expect(find.textContaining(now.toIso8601String()), findsOneWidget);
      expect(find.text('Retry holidays'), findsNothing);
    },
  );

  testWidgets(
    'empty provider success differs from unavailable and displays regional scope',
    (tester) async {
      var empty = true;
      await mount(
        tester,
        (_) async => holidayResponse(
          empty
              ? []
              : [
                  holidayJson(national: false, subdivisions: ['US-CA']),
                ],
        ),
      );
      await select(tester, 'US', '2026');
      expect(
        find.text(
          'The provider returned no public holidays for this selection.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('unavailable'), findsNothing);
      empty = false;
      await tapVisible(tester, find.text('Show holidays'));
      expect(find.textContaining('Regional: US-CA'), findsOneWidget);
    },
  );

  testWidgets('leaving while a request is pending is safe', (tester) async {
    final pending = Completer<http.Response>();
    await mount(tester, (_) => pending.future);
    await select(tester, 'US', '2026');
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(holidayResponse());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
