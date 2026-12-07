import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../core/diagnostics/app_diagnostics.dart';
import '../../../../core/domain/repository_failure.dart';

import '../domain/holiday_service.dart';

/// Nager.Date REST v4. Transport, time and deadline are injectable for tests.
final class NagerHolidayService implements HolidayService {
  NagerHolidayService({
    http.Client Function()? clientFactory,
    DateTime Function()? clock,
    this.timeout = const Duration(seconds: 8),
  }) : _clientFactory = clientFactory ?? http.Client.new,
       _clock = clock ?? DateTime.now;

  final http.Client Function() _clientFactory;
  final DateTime Function() _clock;
  final Duration timeout;
  final _cache = <HolidayQuery, HolidayResult>{};
  final _pending = <HolidayQuery, Future<HolidayResult>>{};

  @override
  Future<HolidayResult> load(HolidayQuery query) => _pending.putIfAbsent(
    query,
    () => _fetch(query).whenComplete(() {
      _pending.remove(query);
    }),
  );

  Future<HolidayResult> _fetch(HolidayQuery query) async {
    http.Client? client;
    try {
      client = _clientFactory();
      final response = await client
          .get(
            Uri.https(
              'date.nager.at',
              '/api/v4/Holidays/${query.countryCode}/${query.year}',
            ),
          )
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw const FormatException('Holiday provider unavailable');
      }
      final holidays = _parse(utf8.decode(response.bodyBytes), query);
      final result = HolidayResult(
        query: query,
        source: HolidaySource.provider,
        holidays: holidays,
        fetchedAt: _clock().toUtc(),
      );
      // Bound session memory; only a fully validated response replaces a cache.
      _cache.remove(query);
      _cache[query] = result;
      if (_cache.length > 12) _cache.remove(_cache.keys.first);
      return result;
    } on Exception catch (error) {
      AppDiagnostics.record(
        DiagnosticEvent.holidays,
        failure: RepositoryFailure.from(error).kind,
      );
      final previous = _cache[query];
      return HolidayResult(
        query: query,
        source: previous == null
            ? HolidaySource.unavailable
            : HolidaySource.cached,
        holidays: previous?.holidays ?? [],
        fetchedAt: previous?.fetchedAt,
      );
    } finally {
      // Closing a per-request client also releases timed-out native/browser IO.
      client?.close();
    }
  }

  List<PublicHoliday> _parse(String body, HolidayQuery query) {
    final json = jsonDecode(body);
    if (json is! List) throw const FormatException('Expected holiday array');
    final holidays = <String, PublicHoliday>{};
    for (final item in json) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Expected holiday object');
      }
      final date = item['date'];
      final name = item['name'];
      final national = item['nationalHoliday'];
      final subdivisions = item['subdivisionCodes'];
      final types = item['holidayTypes'];
      if (date is! String ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
          name is! String ||
          name.trim().isEmpty ||
          item['countryCode'] != query.countryCode ||
          national is! bool ||
          types is! List ||
          types.isEmpty ||
          types.any((value) => value is! String) ||
          (subdivisions != null &&
              (subdivisions is! List ||
                  subdivisions.any(
                    (value) =>
                        value is! String ||
                        !value.startsWith('${query.countryCode}-'),
                  )))) {
        throw const FormatException('Invalid holiday fields');
      }
      final parsed = DateTime.tryParse('${date}T00:00:00Z');
      if (parsed == null ||
          parsed.year != query.year ||
          parsed.toIso8601String().substring(0, 10) != date) {
        throw const FormatException('Invalid holiday date');
      }
      final regions = (subdivisions as List?)?.cast<String>().toSet().toList()
        ?..sort();
      if (!national && (regions == null || regions.isEmpty)) {
        throw const FormatException('Missing regional scope');
      }
      if (!types.contains('Public')) continue;
      final holiday = PublicHoliday(
        date: date,
        name: name.trim(),
        national: national,
        subdivisions: regions ?? [],
      );
      // Exact duplicates collapse, distinct same-day regional entries survive.
      holidays[jsonEncode([
            date,
            holiday.name,
            national,
            holiday.subdivisions,
          ])] =
          holiday;
    }
    final sorted = holidays.values.toList()
      ..sort((a, b) {
        final date = a.date.compareTo(b.date);
        if (date != 0) return date;
        final name = a.name.compareTo(b.name);
        if (name != 0) return name;
        final scope = (a.national ? 0 : 1).compareTo(b.national ? 0 : 1);
        return scope != 0
            ? scope
            : a.subdivisions.join(',').compareTo(b.subdivisions.join(','));
      });
    return sorted;
  }
}
