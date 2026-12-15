import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/repository_failure.dart';
import '../../../../core/state/repository_async.dart';
import '../../planning/application/planning_revision.dart';
import '../../planning/domain/planning_records.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/content_query.dart';
import '../domain/content_search.dart';
import '../domain/content_search_repository.dart';

final contentSearchRepositoryProvider = Provider<ContentSearchRepository>(
  (ref) => throw const RepositoryFailure(FailureKind.unauthenticated),
);

final searchRecordsProvider = FutureProvider.autoDispose
    .family<PlanningRecords, TaskMode>((ref, mode) {
      ref.watch(planningRevisionProvider(mode));
      final repository = ref.watch(contentSearchRepositoryProvider);
      return loadRepository(() async {
        final records = await repository.read(mode);
        if (records.ownerId != repository.ownerId) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        if ([
          ...records.tasks,
          ...records.courses,
          ...records.meetings,
          ...records.habits,
          ...records.focus,
          ...records.calendar,
        ].any((document) => document.mode != mode)) {
          throw const RepositoryFailure(FailureKind.invalidData);
        }
        return records;
      });
    }, retry: manualRepositoryRetry);

final contentSearchViewModelProvider = FutureProvider.autoDispose
    .family<List<ContentResult>, ContentQuery>((ref, query) async {
      if (query.error != null) {
        throw const RepositoryFailure(FailureKind.invalidData);
      }
      final pending = [
        for (final mode in query.mode == null ? TaskMode.values : [query.mode!])
          ref.watch(searchRecordsProvider(mode).future),
      ];
      ref.watch(accountSettingsStateProvider);
      final settings = ref.watch(accountSettingsViewModelProvider)?.state;
      return ContentSearch.compute(
        await Future.wait(pending),
        query,
        timeZone: settings?.ready == true ? settings!.settings.timeZone : null,
      );
    }, retry: manualRepositoryRetry);

void refreshContentSearch(WidgetRef ref, ContentQuery query) {
  for (final mode in query.mode == null ? TaskMode.values : [query.mode!]) {
    ref.invalidate(searchRecordsProvider(mode));
  }
}
