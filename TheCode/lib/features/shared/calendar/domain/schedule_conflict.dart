import 'calendar.dart';

/// Pair of timed occurrences. The intersection excludes its end, so adjacent
/// appointments never conflict. Callers select active, distinct occurrences.
class ScheduleConflict {
  const ScheduleConflict(this.first, this.second);
  final CalendarEntry first, second;
  DateTime get start => first.at!.isAfter(second.at!) ? first.at! : second.at!;
  DateTime get end =>
      first.until!.isBefore(second.until!) ? first.until! : second.until!;

  static int compare(ScheduleConflict a, ScheduleConflict b) {
    final time = a.start.compareTo(b.start);
    if (time != 0) return time;
    final first = a.first.identity.compareTo(b.first.identity);
    return first != 0 ? first : a.second.identity.compareTo(b.second.identity);
  }

  static List<ScheduleConflict> detect(Iterable<CalendarEntry> source) {
    final entries = source.toList()
      ..sort((a, b) {
        final order = a.at!.compareTo(b.at!);
        return order != 0 ? order : a.identity.compareTo(b.identity);
      });
    final conflicts = <ScheduleConflict>[];
    final active = <CalendarEntry>[];
    for (final next in entries) {
      active.removeWhere((e) => !e.until!.isAfter(next.at!));
      for (final prior in active) {
        conflicts.add(ScheduleConflict(prior, next));
      }
      active.add(next);
    }
    return List.unmodifiable(conflicts);
  }

  static List<ScheduleConflict> forDraft(
    CalendarEntry draft,
    Iterable<CalendarEntry> source,
  ) {
    final start = draft.at, end = draft.until;
    if (start == null || end == null || !end.isAfter(start)) {
      throw const FormatException(
        'A proposed event needs a positive interval.',
      );
    }
    final result = <ScheduleConflict>[];
    for (final entry in source) {
      final at = entry.at, until = entry.until;
      // All-day labels and one-off reminders do not reserve an interval.
      if (at == null ||
          until == null ||
          !until.isAfter(at) ||
          !at.isBefore(end) ||
          !until.isAfter(start)) {
        continue;
      }
      if (entry.kind == draft.kind && entry.id == draft.id) continue;
      if (entry.identity == draft.identity) continue;
      result.add(ScheduleConflict(draft, entry));
    }
    return List.unmodifiable(result..sort(ScheduleConflict.compare));
  }
}
