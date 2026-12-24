import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/theme/app_theme.dart';
import 'package:tarteeb/core/widgets/app_button.dart';

double contrast(Color foreground, Color background) {
  final a = foreground.computeLuminance();
  final b = background.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

void main() {
  for (final theme in [AppTheme.light, AppTheme.dark]) {
    test('${theme.brightness.name} text roles meet 4.5:1 contrast', () {
      final c = theme.colorScheme;
      final pairs = <String, (Color, Color)>{
        'primary': (c.onPrimary, c.primary),
        'dashboard action': (AppTheme.sky, AppTheme.charcoal),
        'dashboard caption': (
          Color.alphaBlend(Colors.white70, AppTheme.charcoal),
          AppTheme.charcoal,
        ),
        'primary container': (c.onPrimaryContainer, c.primaryContainer),
        'secondary': (c.onSecondary, c.secondary),
        'secondary container': (c.onSecondaryContainer, c.secondaryContainer),
        'tertiary': (c.onTertiary, c.tertiary),
        'tertiary container': (c.onTertiaryContainer, c.tertiaryContainer),
        'error': (c.onError, c.error),
        'error container': (c.onErrorContainer, c.errorContainer),
        'surface': (c.onSurface, c.surface),
        'workspace label': (c.onSurfaceVariant, c.surface),
        'task card': (c.onSurface, c.surfaceContainerLow),
        'card detail': (c.onSurfaceVariant, c.surfaceContainerLow),
        'card action': (c.primary, c.surfaceContainerLow),
        'exam in progress': (c.tertiary, c.surfaceContainerLow),
        'overdue': (c.error, c.surfaceContainerLow),
        'field validation': (c.error, c.surface),
        'text action': (c.primary, c.surface),
        'navigation label': (c.onSurfaceVariant, c.surfaceContainer),
        'success text and dismiss': (
          c.onSecondaryContainer,
          c.secondaryContainer,
        ),
        'dialog': (c.onSurface, c.surfaceContainerHigh),
        'inverse surface': (c.onInverseSurface, c.inverseSurface),
      };
      for (final entry in pairs.entries) {
        expect(
          contrast(entry.value.$1, entry.value.$2),
          greaterThanOrEqualTo(4.5),
          reason: entry.key,
        );
      }
      expect(contrast(c.outline, c.surface), greaterThanOrEqualTo(3));
      expect(contrast(c.primary, c.primaryContainer), greaterThanOrEqualTo(3));
    });
    testWidgets(
      '${theme.brightness.name} rendered action contrast and targets',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Column(
                children: [
                  for (final variant in AppButtonVariant.values)
                    AppButton(
                      label: 'Save changes',
                      onPressed: () {},
                      variant: variant,
                    ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      },
    );
  }
  test('launcher and splash mark colors exceed 4.5:1 contrast', () {
    expect(contrast(Colors.white, AppTheme.action), greaterThanOrEqualTo(4.5));
  });
}
