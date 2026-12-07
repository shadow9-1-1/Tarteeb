import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/dashboard/data/cached_dashboard_repository.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

class Source implements DashboardRepository {
  @override
  String ownerId = 'owner';
  int reads = 0;
  Completer<DashboardRecords>? gate;
  Object? error;
  @override
  Future<DashboardRecords> read(TaskMode mode) async {
    reads++;
    if (error != null) throw error!;
    return gate?.future ?? DashboardRecords(ownerId: ownerId, timeZone: 'UTC');
  }
}

class SynchronousFailureSource extends Source {
  bool fail = true;
  @override
  Future<DashboardRecords> read(TaskMode mode) {
    if (fail) throw const RepositoryFailure(FailureKind.network);
    return super.read(mode);
  }
}

void main() {
  const mode = TaskMode.campus;
  test(
    'synchronous source failure does not retain a failed pending read',
    () async {
      final source = SynchronousFailureSource();
      final cache = CachedDashboardRepository(source);
      await expectLater(cache.read(mode), throwsA(isA<RepositoryFailure>()));
      source.fail = false;
      expect((await cache.read(mode)).ownerId, 'owner');
    },
  );
  test(
    'one in-flight read; complete snapshots expire and revisions bypass cache',
    () async {
      final source = Source()..gate = Completer();
      var now = DateTime.utc(2026, 12, 8), revision = 0;
      final cache = CachedDashboardRepository(
        source,
        clock: () => now,
        revision: (_) => revision,
      );
      final first = cache.read(mode), second = cache.read(mode);
      expect(source.reads, 1);
      source.gate!.complete(
        DashboardRecords(ownerId: 'owner', timeZone: 'UTC'),
      );
      expect(await first, same(await second));
      source.gate = null;
      await cache.read(mode);
      expect(cache.wasCacheHit(mode), isTrue);
      expect(source.reads, 1);
      await cache.read(TaskMode.personal);
      expect(source.reads, 2);
      revision++;
      await cache.read(mode);
      expect(source.reads, 3);
      now = now.add(const Duration(seconds: 61));
      await cache.read(mode);
      expect(source.reads, 4);
      cache.invalidate(mode);
      await cache.read(mode);
      expect(source.reads, 5);
      cache.dispose();
    },
  );
  test('failed refresh has no stale fallback and can be retried', () async {
    final source = Source();
    final cache = CachedDashboardRepository(source);
    await cache.read(mode);
    cache.invalidate(mode);
    source.error = const RepositoryFailure(FailureKind.network);
    await expectLater(cache.read(mode), throwsA(isA<RepositoryFailure>()));
    source.error = null;
    await cache.read(mode);
    expect(source.reads, 3);
  });
  test(
    'revocation and disposal prevent cached access and late publication',
    () async {
      final source = Source()..gate = Completer();
      var active = true;
      final cache = CachedDashboardRepository(source, isCurrent: () => active);
      final pending = cache.read(mode);
      active = false;
      source.gate!.complete(
        DashboardRecords(ownerId: 'owner', timeZone: 'UTC'),
      );
      await expectLater(pending, throwsA(isA<RepositoryFailure>()));
      await expectLater(cache.read(mode), throwsA(isA<RepositoryFailure>()));
      cache.dispose();
      active = true;
      await expectLater(cache.read(mode), throwsA(isA<RepositoryFailure>()));
      expect(source.reads, 1);
    },
  );
  test('invalidated pending read cannot overwrite a newer snapshot', () async {
    final source = Source()..gate = Completer();
    final old = source.gate!;
    final cache = CachedDashboardRepository(source);
    final pending = cache.read(mode);
    cache.invalidate(mode);
    source.gate = null;
    final current = await cache.read(mode);
    old.complete(DashboardRecords(ownerId: 'owner', timeZone: 'UTC'));
    await expectLater(pending, throwsA(isA<RepositoryFailure>()));
    expect(await cache.read(mode), same(current));
  });
  test('foreign records are rejected and never cached', () async {
    final source = Source()..gate = Completer();
    final cache = CachedDashboardRepository(source);
    final pending = cache.read(mode);
    source.gate!.complete(DashboardRecords(ownerId: 'other', timeZone: 'UTC'));
    await expectLater(pending, throwsA(isA<RepositoryFailure>()));
    source.gate = null;
    expect((await cache.read(mode)).ownerId, 'owner');
    expect(source.reads, 2);
  });
  test('revocation blocks an already cached snapshot', () async {
    var active = true;
    final cache = CachedDashboardRepository(Source(), isCurrent: () => active);
    await cache.read(mode);
    active = false;
    await expectLater(cache.read(mode), throwsA(isA<RepositoryFailure>()));
  });
}
