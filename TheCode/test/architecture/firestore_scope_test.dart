import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Firestore collection access stays under an explicit user path', () {
    final violations = <String>[];
    final collectionCall = RegExp(r'''\.collection\s*\(\s*['"]([^'"]+)['"]''');
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      if (RegExp(r'\.collection\s*\(').allMatches(source).length !=
          collectionCall.allMatches(source).length) {
        violations.add(
          '${file.path}: non-literal collection path needs an owner-scope review',
        );
      }
      if (RegExp(r'\.collectionGroup\s*\(').hasMatch(source)) {
        violations.add(file.path);
      }
      for (final call in collectionCall.allMatches(source)) {
        final segments = call[1]!.split('/');
        if (segments.length < 3 ||
            segments.first != 'users' ||
            segments[1].isEmpty) {
          violations.add('${file.path}: ${call[1]}');
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason: 'Do not enumerate users or use global collection-group queries.',
    );
  });
}
