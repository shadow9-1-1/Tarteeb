import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/main.dart' as entry;

import '../support/navigation.dart';

void main() {
  setUp(mockNavigationPreferences);
  // Run this file separately with production defines or mismatched native flavor
  // to verify compile-time values actually reach the real entry point.
  testWidgets('compiled configuration reaches bootstrap', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('tarteeb/client-config'),
      (call) async => '{}',
    );
    final frameworkHandler = FlutterError.onError;
    final platformHandler = PlatformDispatcher.instance.onError;
    final errorBuilder = ErrorWidget.builder;
    try {
      await entry.main();
    } finally {
      FlutterError.onError = frameworkHandler;
      PlatformDispatcher.instance.onError = platformHandler;
      ErrorWidget.builder = errorBuilder;
    }
    await tester.pumpAndSettle();
    const environment = String.fromEnvironment('APP_ENV');
    const flavor = String.fromEnvironment('FLUTTER_APP_FLAVOR');
    // Widget tests have no native production client options. Missing
    // configuration and mismatched flavor must both fail closed.
    if (environment == 'production' || flavor == 'production') {
      expect(
        find.text(
          'This build is not configured correctly. Please contact the app team.',
        ),
        findsOneWidget,
      );
      expect(find.text('Campus tasks'), findsNothing);
      expect(find.text('Enter demo workspace'), findsNothing);
      expect(find.text('Review lecture notes'), findsNothing);
    } else {
      await enterDemo(tester);
      expect(find.text('Prototyping workshop'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
