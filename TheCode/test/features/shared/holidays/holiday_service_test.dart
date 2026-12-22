import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tarteeb/features/shared/holidays/data/nager_holiday_service.dart';
import 'package:tarteeb/features/shared/holidays/domain/holiday_service.dart';

import '../../../support/holidays.dart';

void main() {
  final query = HolidayQuery('US', 2026);
  final now = DateTime.utc(2026, 12, 4, 10);

  test('query normalization, equality and bounds are deterministic', () {
    expect(HolidayQuery(' us ', 2026), query);
    expect(HolidayQuery('us', 2026).hashCode, query.hashCode);
    for (final code in ['', 'USA', '../US', '1A']) {
      expect(() => HolidayQuery(code, 2026), throwsArgumentError);
    }
    for (final year in [1899, 2101]) {
      expect(() => HolidayQuery('US', year), throwsArgumentError);
    }
    expect(HolidayQuery('US', 1900).year, 1900);
    expect(HolidayQuery('US', 2100).year, 2100);
  });

  test(
    'HTTPS query, UTF-8, sorting, scope, public filter and exact duplicates',
    () async {
      final client = TrackingHolidayClient((request) async {
        expect(request.method, 'GET');
        expect(request.headers, isEmpty);
        expect(request.bodyBytes, isEmpty);
        expect(
          request.url.toString(),
          'https://date.nager.at/api/v4/Holidays/US/2026',
        );
        return holidayResponse([
          holidayJson(date: '2026-12-25', name: 'Later'),
          holidayJson(name: 'Événement'),
          holidayJson(name: 'Événement'),
          holidayJson(
            name: 'Regional',
            national: false,
            subdivisions: ['US-NY', 'US-CA'],
          ),
          holidayJson(
            name: 'Regional',
            national: false,
            subdivisions: ['US-TX'],
          ),
          holidayJson(name: 'Observance', types: ['Observance']),
        ]);
      });
      final service = NagerHolidayService(
        clientFactory: () => client,
        clock: () => now,
      );
      final result = await service.load(query);
      expect(result.source, HolidaySource.provider);
      expect(result.query, query);
      expect(result.fetchedAt, now);
      expect(result.holidays.map((h) => h.name), [
        'Regional',
        'Regional',
        'Événement',
        'Later',
      ]);
      expect(result.holidays.first.subdivisions, ['US-CA', 'US-NY']);
      expect(result.holidays.first.date, '2026-01-01');
      expect(() => result.holidays.clear(), throwsUnsupportedError);
      expect(
        () => result.holidays.first.subdivisions.clear(),
        throwsUnsupportedError,
      );
      expect(client.closed, isTrue);
    },
  );

  for (final failure in [
    'offline',
    'timeout',
    'bad JSON',
    'HTTP 503',
    'HTTP 404',
    'HTTP 429',
    'invalid UTF-8',
  ]) {
    test(
      '$failure returns unavailable, or exact-key saved dates and original age',
      () async {
        var fail = false;
        final clients = <TrackingHolidayClient>[];
        var clock = now;
        final service = NagerHolidayService(
          clock: () => clock,
          timeout: const Duration(milliseconds: 5),
          clientFactory: () {
            final client = TrackingHolidayClient((_) async {
              if (!fail) return holidayResponse();
              return switch (failure) {
                'offline' => throw http.ClientException('Network unavailable'),
                'timeout' => Completer<http.Response>().future,
                'bad JSON' => http.Response('{broken', 200),
                'HTTP 503' => http.Response('Down', 503),
                'HTTP 429' => http.Response('Rate limited', 429),
                'invalid UTF-8' => http.Response.bytes([0xc3, 0x28], 200),
                _ => http.Response('Unsupported country', 404),
              };
            });
            clients.add(client);
            return client;
          },
        );
        await service.load(query);
        clock = now.add(const Duration(days: 3));
        fail = true;
        final saved = await service.load(query);
        expect(saved.source, HolidaySource.cached);
        expect(saved.fetchedAt, now);
        expect(saved.holidays.single.name, 'New Year');
        for (final other in [
          HolidayQuery('EG', 2026),
          HolidayQuery('US', 2027),
        ]) {
          final empty = await service.load(other);
          expect(empty.source, HolidaySource.unavailable);
          expect(empty.holidays, isEmpty);
          expect(empty.fetchedAt, isNull);
        }
        expect(clients.every((client) => client.closed), isTrue);
        fail = false;
        final recovered = await service.load(query);
        expect(recovered.source, HolidaySource.provider);
        expect(recovered.fetchedAt, clock);
      },
    );
  }

  final invalidRows = <String, Object?>{
    'wrong country': {...holidayJson(), 'countryCode': 'EG'},
    'wrong year': {...holidayJson(), 'date': '2027-01-01'},
    'overflow date': {...holidayJson(), 'date': '2026-02-30'},
    'timestamp': {...holidayJson(), 'date': '2026-01-01T00:00:00Z'},
    'empty name': {...holidayJson(), 'name': '  '},
    'missing types': {...holidayJson()}..remove('holidayTypes'),
    'bad scope': {...holidayJson(), 'nationalHoliday': 'true'},
    'missing regional scope': holidayJson(national: false),
    'wrong subdivision country': holidayJson(
      national: false,
      subdivisions: ['EG-C'],
    ),
    'wrong field type': {
      ...holidayJson(),
      'subdivisionCodes': [42],
    },
    'null row': null,
  };
  for (final entry in invalidRows.entries) {
    test(
      '${entry.key} rejects entire response without poisoning saved dates',
      () async {
        var body = jsonEncode([holidayJson()]);
        final service = NagerHolidayService(
          clientFactory: () =>
              TrackingHolidayClient((_) async => http.Response(body, 200)),
        );
        await service.load(query);
        body = jsonEncode([holidayJson(name: 'Partial data'), entry.value]);
        final result = await service.load(query);
        expect(result.source, HolidaySource.cached);
        expect(result.holidays.single.name, 'New Year');
      },
    );
  }

  test(
    'wrong root is unavailable; valid empty result is a provider success',
    () async {
      var body = '{}';
      final service = NagerHolidayService(
        clientFactory: () =>
            TrackingHolidayClient((_) async => http.Response(body, 200)),
      );
      expect((await service.load(query)).source, HolidaySource.unavailable);
      body = '[]';
      final result = await service.load(query);
      expect(result.source, HolidaySource.provider);
      expect(result.holidays, isEmpty);
    },
  );

  test('concurrent equivalent queries share one request', () async {
    var calls = 0;
    final response = Completer<http.Response>();
    final service = NagerHolidayService(
      clientFactory: () => TrackingHolidayClient((_) {
        calls++;
        return response.future;
      }),
    );
    final first = service.load(query);
    final second = service.load(HolidayQuery('us', 2026));
    response.complete(holidayResponse());
    expect(await first, same(await second));
    expect(calls, 1);
  });

  test(
    'late timed-out response cannot overwrite a later successful refresh',
    () async {
      final late = Completer<http.Response>();
      var calls = 0;
      final service = NagerHolidayService(
        timeout: const Duration(milliseconds: 5),
        clientFactory: () => TrackingHolidayClient((_) async {
          calls++;
          if (calls == 1) return late.future;
          if (calls == 2) return holidayResponse([holidayJson(name: 'Fresh')]);
          throw http.ClientException('Offline');
        }),
      );
      expect((await service.load(query)).source, HolidaySource.unavailable);
      await service.load(query);
      late.complete(holidayResponse([holidayJson(name: 'Stale')]));
      await Future<void>.delayed(Duration.zero);
      expect((await service.load(query)).holidays.single.name, 'Fresh');
    },
  );

  test('valid leap day and bounded session cache', () async {
    var fail = false;
    final service = NagerHolidayService(
      clientFactory: () => TrackingHolidayClient((request) async {
        if (fail) throw http.ClientException('Offline');
        final year = int.parse(request.url.pathSegments.last);
        return holidayResponse([
          holidayJson(date: '$year-${year == 2024 ? '02-29' : '01-01'}'),
        ]);
      }),
    );
    for (var year = 2024; year <= 2036; year++) {
      expect(
        (await service.load(HolidayQuery('US', year))).source,
        HolidaySource.provider,
      );
    }
    fail = true;
    expect(
      (await service.load(HolidayQuery('US', 2024))).source,
      HolidaySource.unavailable,
    );
    expect(
      (await service.load(HolidayQuery('US', 2036))).source,
      HolidaySource.cached,
    );
  });

  for (final cached in [false, true]) {
    for (final failure in ['body timeout', 'body disconnect']) {
      test(
        '$failure falls back with cached=$cached and closes transport',
        () async {
          final clients = <TrackingHolidayStreamClient>[];
          final body = StreamController<List<int>>();
          var seed = cached;
          final service = NagerHolidayService(
            timeout: const Duration(milliseconds: 10),
            clock: () => now,
            clientFactory: () {
              final client = TrackingHolidayStreamClient((_) async {
                if (seed) {
                  return http.StreamedResponse(
                    Stream.value(utf8.encode(jsonEncode([holidayJson()]))),
                    200,
                  );
                }
                return http.StreamedResponse(body.stream, 200);
              });
              clients.add(client);
              return client;
            },
          );
          if (seed) await service.load(query);
          seed = false;
          final request = service.load(query);
          body.add(utf8.encode('[{"date":'));
          if (failure == 'body disconnect') {
            body.addError(
              http.ClientException('Connection closed during body'),
            );
          }
          final result = await request;
          expect(
            result.source,
            cached ? HolidaySource.cached : HolidaySource.unavailable,
          );
          expect(result.fetchedAt, cached ? now : isNull);
          expect(
            result.holidays.map((holiday) => holiday.name),
            cached ? ['New Year'] : isEmpty,
          );
          expect(clients.every((client) => client.closed), isTrue);
          // Release the synthetic stream after timeout; a late body completion
          // must not create an unhandled error or replace the validated cache.
          await body.close();
        },
      );
    }
  }

  test(
    'cached empty success stays distinguishable from cold failure and restart',
    () async {
      var offline = false;
      final service = NagerHolidayService(
        clock: () => now,
        clientFactory: () => TrackingHolidayClient((_) async {
          if (offline) throw http.ClientException('Offline');
          return holidayResponse([]);
        }),
      );
      expect((await service.load(query)).source, HolidaySource.provider);
      offline = true;
      final cached = await service.load(query);
      expect(cached.source, HolidaySource.cached);
      expect(cached.holidays, isEmpty);
      expect(cached.fetchedAt, now);
      final restarted = NagerHolidayService(
        clientFactory: () => TrackingHolidayClient(
          (_) async => throw http.ClientException('Offline'),
        ),
      );
      final cold = await restarted.load(query);
      expect(cold.source, HolidaySource.unavailable);
      expect(cold.holidays, isEmpty);
      expect(cold.fetchedAt, isNull);
    },
  );
}
