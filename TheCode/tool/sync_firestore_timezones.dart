import 'dart:io';

import 'package:timezone/data/latest_all.dart' as data;
import 'package:timezone/timezone.dart' as tz;

/// Keep rules validation aligned with the pinned Dart timezone database.
void main() {
  data.initializeTimeZones();
  final zones = tz.timeZoneDatabase.locations.keys.toList()..sort();
  final file = File('firestore.rules');
  final rules = file.readAsStringSync();
  const begin =
      '// BEGIN GENERATED TIME ZONES (tool/sync_firestore_timezones.dart)';
  const end = '// END GENERATED TIME ZONES';
  final start = rules.indexOf(begin) + begin.length;
  final finish = rules.indexOf(end, start);
  if (start < begin.length || finish < 0) {
    throw StateError('Missing rule markers.');
  }
  // Short-circuit by region: one flat list can exceed the rules evaluator's
  // 1000-expression budget when combined with entity validation.
  final groups = <String, List<String>>{};
  for (final zone in zones) {
    final slash = zone.indexOf('/');
    final prefix = slash < 0 ? '' : zone.substring(0, slash);
    groups.putIfAbsent(prefix, () => []).add(zone);
  }
  final branches = groups.entries
      .map((entry) {
        final condition = entry.key.isEmpty
            ? "!v.matches('.*/.*')"
            : "v.matches('${entry.key}/.*')";
        return "        ($condition && v in [\n${entry.value.map((z) => "          '$z'").join(',\n')}\n        ])";
      })
      .join(' ||\n');
  final replacement =
      '\n      return v is string && (\n$branches\n      );\n      ';
  file.writeAsStringSync(rules.replaceRange(start, finish, replacement));
  stdout.writeln('Synchronized ${zones.length} time zones.');
}
