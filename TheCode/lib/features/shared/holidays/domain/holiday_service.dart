/// A normalized country/year is also the cache and asynchronous request key.
final class HolidayQuery {
  factory HolidayQuery(String countryCode, int year) {
    final country = countryCode.trim().toUpperCase();
    if (countryError(country) != null || yearError('$year') != null) {
      throw ArgumentError('Invalid holiday country or year');
    }
    return HolidayQuery._(country, year);
  }

  const HolidayQuery._(this.countryCode, this.year);
  final String countryCode;
  final int year;

  static String? countryError(String value) =>
      RegExp(r'^[A-Z]{2}$').hasMatch(value.trim().toUpperCase())
      ? null
      : 'Enter a two-letter country code, such as EG or US.';

  static String? yearError(String value) {
    final year = int.tryParse(value.trim());
    return year != null && year >= 1900 && year <= 2100
        ? null
        : 'Enter a year from 1900 to 2100.';
  }

  @override
  bool operator ==(Object other) =>
      other is HolidayQuery &&
      countryCode == other.countryCode &&
      year == other.year;

  @override
  int get hashCode => Object.hash(countryCode, year);
}

final class PublicHoliday {
  PublicHoliday({
    required this.date,
    required this.name,
    required this.national,
    required List<String> subdivisions,
  }) : subdivisions = List.unmodifiable(subdivisions);

  /// Validated ISO date-only value; never converted through a time zone.
  final String date;
  final String name;
  final bool national;
  final List<String> subdivisions;
}

enum HolidaySource { provider, cached, unavailable }

final class HolidayResult {
  HolidayResult({
    required this.query,
    required this.source,
    required List<PublicHoliday> holidays,
    this.fetchedAt,
  }) : holidays = List.unmodifiable(holidays);

  final HolidayQuery query;
  final HolidaySource source;
  final List<PublicHoliday> holidays;
  final DateTime? fetchedAt;
}

abstract interface class HolidayService {
  /// Failure yields the last validated snapshot for this exact query, or an
  /// explicitly unavailable empty result. An empty fallback is not a claim
  /// that the selected country has no holidays.
  Future<HolidayResult> load(HolidayQuery query);
}
