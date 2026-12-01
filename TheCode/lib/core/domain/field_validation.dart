/// Calendar dates use an exact date-only representation, never parser rollover.
String? validateDate(String? value, {bool required = false}) {
  if (value == null || value.isEmpty) {
    return required ? 'Enter a date as YYYY-MM-DD.' : null;
  }
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    return 'Enter a valid date as YYYY-MM-DD.';
  }
  final date = DateTime.tryParse('${value}T00:00:00Z');
  return date != null &&
          date.year >= 1 &&
          date.toIso8601String().substring(0, 10) == value
      ? null
      : 'Enter a valid date as YYYY-MM-DD.';
}

String? validateTime(String? value, {bool required = false}) {
  if (value == null || value.isEmpty) {
    return required ? 'Enter a time as HH:mm (24-hour).' : null;
  }
  return RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value)
      ? null
      : 'Enter a valid time as HH:mm (00:00–23:59).';
}

String? validateTimeInterval(DateTime? start, DateTime? end) {
  if (start == null && end == null) return null;
  if (start == null) return 'Enter a start date and time.';
  if (end == null) return 'Enter an end date and time.';
  if ([
    start,
    end,
  ].any((date) => date.toUtc().year < 1 || date.toUtc().year > 9999)) {
    return 'Choose a date between years 0001 and 9999.';
  }
  return end.isAfter(start) ? null : 'End must be later than start.';
}

enum IntervalField { startDate, startTime, endDate, endTime }

Map<IntervalField, String> intervalInputFor(DateTime? start, DateTime? end) {
  String part(DateTime? instant, bool date) {
    if (instant == null) return '';
    final text = instant.toLocal().toIso8601String();
    return date ? text.substring(0, 10) : text.substring(11, 16);
  }

  return {
    IntervalField.startDate: part(start, true),
    IntervalField.startTime: part(start, false),
    IntervalField.endDate: part(end, true),
    IntervalField.endTime: part(end, false),
  };
}

class IntervalValidation {
  IntervalValidation(Map<IntervalField, String> errors, {this.start, this.end})
    : errors = Map.unmodifiable(errors);
  final Map<IntervalField, String> errors;
  final DateTime? start, end;
  bool get isValid => errors.isEmpty;
}

/// Empty schedules are allowed; entering any component requires the full pair.
/// Local times that the device clock normalizes (such as a DST gap) are rejected.
IntervalValidation validateIntervalInput(Map<IntervalField, String> input) {
  final values = {
    for (final field in IntervalField.values)
      field: (input[field] ?? '').trim(),
  };
  if (values.values.every((value) => value.isEmpty)) {
    return IntervalValidation({});
  }
  final errors = <IntervalField, String>{};
  for (final field in IntervalField.values) {
    final error =
        field == IntervalField.startDate || field == IntervalField.endDate
        ? validateDate(values[field], required: true)
        : validateTime(values[field], required: true);
    if (error != null) errors[field] = error;
  }
  if (errors.isNotEmpty) return IntervalValidation(errors);
  DateTime? parse(IntervalField dateField, IntervalField timeField) {
    final date = DateTime.parse('${values[dateField]}T00:00:00Z');
    final time = values[timeField]!.split(':').map(int.parse).toList();
    final result = DateTime(date.year, date.month, date.day, time[0], time[1]);
    if (result.year != date.year ||
        result.month != date.month ||
        result.day != date.day ||
        result.hour != time[0] ||
        result.minute != time[1]) {
      errors[timeField] =
          'This local time does not exist. Choose another time.';
      return null;
    }
    return result;
  }

  final start = parse(IntervalField.startDate, IntervalField.startTime);
  final end = parse(IntervalField.endDate, IntervalField.endTime);
  if (errors.isEmpty) {
    final error = validateTimeInterval(start, end);
    if (error != null) errors[IntervalField.endTime] = error;
  }
  return IntervalValidation(errors, start: start, end: end);
}
