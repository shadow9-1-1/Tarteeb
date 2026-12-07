import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'application logging stays inside the reviewed diagnostics boundary',
    () {
      final violations = <String>[];
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>()) {
        final path = file.path.replaceAll('\\', '/');
        if (!path.endsWith('.dart') || path.endsWith('/app_diagnostics.dart')) {
          continue;
        }
        final source = file.readAsStringSync();
        if (RegExp(r'\b(print|debugPrint|debugPrintStack|log)\s*\(')
                .hasMatch(source) ||
            source.contains('dart:developer') ||
            source.contains('FlutterError.presentError') ||
            source.contains('dumpErrorToConsole') ||
            source.contains('setLoggingEnabled(true)')) {
          violations.add(path);
        }
      }
      expect(
        violations,
        isEmpty,
        reason: 'Use AppDiagnostics with enum values only.',
      );
    },
  );

  test('Firebase Analytics and Crashlytics are absent from dependencies', () {
    final dependencies = File('pubspec.lock').readAsStringSync();
    expect(dependencies, isNot(contains('firebase_analytics')));
    expect(dependencies, isNot(contains('firebase_crashlytics')));
  });
}
