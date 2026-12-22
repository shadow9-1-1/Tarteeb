import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/repository_failure.dart';
import '../../../../core/state/repository_async.dart';
import '../../planning/application/planning_revision.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/productivity_summary.dart';

final productivitySummaryRepositoryProvider =
    Provider<ProductivitySummaryRepository>(
      (ref) => throw const RepositoryFailure(FailureKind.unauthenticated),
      retry: manualRepositoryRetry,
    );
final summaryRecordsProvider = FutureProvider.autoDispose
    .family<SummaryRecords, TaskMode>((ref, mode) {
      ref.watch(planningRevisionProvider(mode));
      final repository = ref.watch(productivitySummaryRepositoryProvider);
      return loadRepository(() async {
        final records = await repository.read(mode);
        if (records.ownerId != repository.ownerId || records.mode != mode) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        return records;
      });
    }, retry: manualRepositoryRetry);

final summaryViewModelProvider = FutureProvider.autoDispose
    .family<ProductivitySummary, (TaskMode, SummaryRange)>((
      ref,
      selection,
    ) async {
      if (selection.$2.error != null) {
        throw const RepositoryFailure(FailureKind.invalidData);
      }
      final pending = ref.watch(summaryRecordsProvider(selection.$1).future);
      ref.watch(accountSettingsStateProvider);
      final settings = ref.watch(accountSettingsViewModelProvider)?.state;
      return ProductivitySummary.compute(
        await pending,
        selection.$2,
        timeZone: settings?.ready == true ? settings!.settings.timeZone : null,
      );
    }, retry: manualRepositoryRetry);
