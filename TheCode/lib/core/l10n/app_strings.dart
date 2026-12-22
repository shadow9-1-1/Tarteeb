import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'arabic_messages.dart';
export 'arabic_messages.dart' show englishLanguageName, arabicLanguageName;

const appLocales = [Locale('en'), Locale('ar')];
const appDelegates = GlobalMaterialLocalizations.delegates;

final _slot = RegExp(r'\{(\d+)\}');

extension AppStrings on BuildContext {
  bool get arabic => Localizations.maybeLocaleOf(this)?.languageCode == 'ar';

  /// Call only with application copy. Pass names and other content as slots.
  String tr(String key, [List<Object?> values = const []]) {
    final message = arabic ? arabicMessages[key] ?? key : key;
    if (values.isEmpty) return message;
    return message.replaceAllMapped(_slot, (match) {
      final value = values[int.parse(match[1]!)];
      if (arabic && value is int && value >= 0) {
        return MaterialLocalizations.of(this).formatDecimal(value);
      }
      return '$value';
    });
  }

  String? validation(String? error) => error == null ? null : feedback(error);

  /// Domain validators and progress models are UI-independent. Only these
  /// known messages are adapted here, never arbitrary record titles or notes.
  String feedback(String message) {
    if (!arabic) return message;
    if (arabicMessages[message] case final translated?) return translated;
    for (final entry in _feedbackPatterns.entries) {
      final match = entry.key.firstMatch(message);
      if (match == null) continue;
      return tr(entry.value, [
        for (var i = 1; i <= match.groupCount; i++)
          _feedbackArgument(match[i]!),
      ]);
    }
    return message;
  }

  Object _feedbackArgument(String value) {
    if (_isoDay.hasMatch(value)) return displayDate(value);
    return int.tryParse(value) ?? tr(value);
  }

  /// The caller resolves the time zone. Only the wall-clock components are
  /// formatted here, respecting both the locale and the device's 24-hour setting.
  String displayTime(DateTime local) =>
      MaterialLocalizations.of(this).formatTimeOfDay(
        TimeOfDay.fromDateTime(local),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(this),
      );

  /// Format a display value after the feature has resolved its time zone.
  /// Keep the original wire format for editing, search and persistence.
  String displayDate(String? input) {
    final value = input ?? '';
    if (!arabic) return value;
    // Preserve calendar fields even when the device zone skips that local time.
    final date = DateTime.tryParse(
      _isoDay.hasMatch(value)
          ? '${value}T00:00:00Z'
          : _wallDate.hasMatch(value)
          ? '${value}Z'
          : value,
    );
    if (date == null) return value;
    final local = MaterialLocalizations.of(this);
    final day = local.formatShortDate(date);
    if (value.length == 10) return day;
    return tr('{0}, {1}', [day, displayTime(date)]);
  }
}

final _isoDay = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _wallDate = RegExp(r'^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(:\d{2})?$');
final _feedbackPatterns = {
  RegExp(r'^Task marked (to do|in progress|completed)\.$'): 'Task marked {0}.',
  RegExp(r'^Completed · Target (.+)$'): 'Completed · Target {0}',
  RegExp(r'^Due today · (.+)$'): 'Due today · {0}',
  RegExp(r'^Overdue · (.+)$'): 'Overdue · {0}',
  RegExp(r'^Target (.+)$'): 'Target {0}',
  RegExp(r'^Due (\d{4}-\d{2}-\d{2})$'): 'Due {0}',
  RegExp(r'^Scheduled (\d{4}-\d{2}-\d{2})$'): 'Scheduled {0}',
  RegExp(r'^(\d{4}-\d{2}-\d{2}) to (\d{4}-\d{2}-\d{2})$'): '{0} to {1}',
  RegExp(r'^(\d+)h (\d+)m (\d+)s$'): '{0}h {1}m {2}s',
  RegExp(r'^(\d+) of (\d+) checklist items complete$'):
      '{0} of {1} checklist items complete',
  RegExp(r'^(\d+) of (\d+) subtasks? complete$'):
      '{0} of {1} subtasks complete',
  RegExp(r'^(\d+) of (\d+) milestones? complete$'):
      '{0} of {1} milestones complete',
  RegExp(r'^(\d+) of (\d+) complete · (\d+) overdue$'):
      '{0} of {1} complete · {2} overdue',
  RegExp(r'^(\d+) days each week$'): '{0} days each week',
  RegExp(r'^Use at most (\d+) characters\.$'): 'Use at most {0} characters.',
  RegExp(r'^Enter the course (\w+)\.$'): 'Enter the course {0}.',
  RegExp(r'^Choose a valid local time in (.+)\.$'):
      'Choose a valid local time in {0}.',
  RegExp(r'^This time does not exist in (.+)\. Choose another time\.$'):
      'This time does not exist in {0}. Choose another time.',
  RegExp(r'^Include at least one (\w+) in the date range\.$'):
      'Include at least one {0} in the date range.',
  RegExp(r'^Grade (.+) appears twice\.$'): 'Grade {0} appears twice.',
  RegExp(r'^Enter points from 0 to 100 for (.+)\.$'):
      'Enter points from 0 to 100 for {0}.',
  RegExp(r'^(.+) does not exist on this date in (.+)\. Choose another time\.$'):
      '{0} does not exist on this date in {1}. Choose another time.',
};
