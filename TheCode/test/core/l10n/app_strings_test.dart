import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/l10n/app_strings.dart';
import 'package:tarteeb/core/l10n/arabic_messages.dart';

void main() {
  test('all countdown units have localized message templates', () {
    for (final unit in ['day', 'days', 'hr', 'min', 'sec']) {
      expect(arabicMessages, contains('{0} $unit'));
    }
  });

  for (final locale in appLocales) {
    for (final use24h in [false, true]) {
      testWidgets('$locale calendar dates and clock format, 24h=$use24h', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: appLocales,
            localizationsDelegates: appDelegates,
            home: MediaQuery(
              data: MediaQueryData(alwaysUse24HourFormat: use24h),
              child: const Scaffold(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(Scaffold));
        final material = MaterialLocalizations.of(context);
        final day = DateTime.utc(2028, 2, 29);
        final formatted = material.formatShortDate(day);
        expect(
          context.displayDate('2028-02-29'),
          context.arabic ? formatted : '2028-02-29',
        );
        for (final hour in [0, 12, 23]) {
          final time = material.formatTimeOfDay(
            TimeOfDay(hour: hour, minute: 5),
            alwaysUse24HourFormat: use24h,
          );
          final local = DateTime.utc(2028, 2, 29, hour, 5);
          expect(context.displayTime(local), time);
          final stamp = local.toIso8601String().substring(0, 16);
          expect(
            context.displayDate(stamp),
            context.arabic ? '$formatted، $time' : stamp,
          );
        }
        expect(
          context.tr('{0}: {1}', [context.tr('Mark complete'), 'Campus {0}']),
          context.arabic
              ? 'وضع علامة الإنجاز: Campus {0}'
              : 'Mark complete: Campus {0}',
        );
      });
    }
  }
}
