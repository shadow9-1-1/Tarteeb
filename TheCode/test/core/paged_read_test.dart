import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/state/paged_read.dart';

void main() {
  test(
    'bounded cursor reads preserve all results including exact/full pages',
    () async {
      for (final count in [0, 99, 100, 101, 250]) {
        var calls = 0;
        final values = await readAllPages<int, int>(
          checkSession: () {},
          fetch: (cursor, limit) async {
            calls++;
            expect(limit, 100);
            final start = cursor ?? 0;
            final end = (start + limit).clamp(0, count);
            return ReadPage(
              List.generate(end - start, (i) => start + i),
              end - start == limit ? end : null,
            );
          },
        );
        expect(values, List.generate(count, (i) => i));
        expect(calls, count ~/ 100 + 1);
        expect(() => values.add(1), throwsUnsupportedError);
      }
    },
  );
  test(
    'page failure and revoked session never return partial results',
    () async {
      var active = true;
      await expectLater(
        readAllPages<int, int>(
          checkSession: () {
            if (!active) throw StateError('Revoked');
          },
          fetch: (cursor, limit) async {
            if (cursor != null) {
              active = false;
            }
            return ReadPage([1], cursor == null ? 1 : null);
          },
        ),
        throwsStateError,
      );
    },
  );
  test('deadline stops paging after a timed-out request', () async {
    final gate = Completer<ReadPage<int, int>>();
    var calls = 0;
    await expectLater(
      readAllPages<int, int>(
        checkSession: () {},
        timeout: const Duration(milliseconds: 10),
        fetch: (_, _) {
          calls++;
          return gate.future;
        },
      ),
      throwsA(isA<TimeoutException>()),
    );
    gate.complete(const ReadPage([1], 1));
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
  });
  test('a later page failure rejects the entire read', () async {
    var calls = 0;
    await expectLater(
      readAllPages<int, int>(
        checkSession: () {},
        fetch: (cursor, limit) async {
          calls++;
          if (cursor != null) throw const FormatException('Invalid fixture');
          return const ReadPage([1], 1);
        },
      ),
      throwsFormatException,
    );
    expect(calls, 2);
  });
}
