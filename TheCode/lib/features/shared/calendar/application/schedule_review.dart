import '../domain/calendar.dart';
import '../domain/schedule_conflict.dart';

/// The exact proposal and saved occurrences covered by one warning.
class ScheduleReview {
  ScheduleReview(this.zone, Iterable<ScheduleConflict> conflicts)
    : conflicts = List.unmodifiable(
        conflicts.toList()..sort(ScheduleConflict.compare),
      );

  final String zone;
  final List<ScheduleConflict> conflicts;

  static bool _sameEntry(CalendarEntry a, CalendarEntry b) =>
      a.kind == b.kind &&
      a.id == b.id &&
      a.identity == b.identity &&
      a.title == b.title &&
      a.at!.isAtSameMomentAs(b.at!) &&
      a.until!.isAtSameMomentAs(b.until!);

  bool _matches(ScheduleReview other) {
    if (zone != other.zone || conflicts.length != other.conflicts.length) {
      return false;
    }
    for (var i = 0; i < conflicts.length; i++) {
      final a = conflicts[i], b = other.conflicts[i];
      if (!_sameEntry(a.first, b.first) || !_sameEntry(a.second, b.second)) {
        return false;
      }
    }
    return true;
  }

  /// Callers bind the read to one account, mode and immutable draft. A failed
  /// read is never interpreted as free time. A decision to keep an overlap
  /// must still match a fresh snapshot before the caller can write. A null
  /// review means the proposal itself is no longer eligible.
  static Future<bool> confirm({
    required bool Function() isCurrent,
    required Future<ScheduleReview?> Function() read,
    required Future<bool> Function(ScheduleReview review, bool changed) ask,
    required Future<bool> Function(Object error) retry,
  }) async {
    ScheduleReview? accepted;
    while (isCurrent()) {
      final ScheduleReview? latest;
      try {
        latest = await read();
      } catch (error) {
        if (!isCurrent() || !await retry(error)) return false;
        continue;
      }
      if (!isCurrent() || latest == null) return false;
      if (latest.conflicts.isEmpty ||
          (accepted != null && accepted._matches(latest))) {
        return true;
      }
      if (!await ask(latest, accepted != null)) return false;
      accepted = latest;
    }
    return false;
  }
}
