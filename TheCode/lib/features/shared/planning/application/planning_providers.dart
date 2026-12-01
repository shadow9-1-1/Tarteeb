import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/repository_failure.dart';
import '../../../../core/state/repository_async.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/planning_document.dart';
import '../domain/planning_repository.dart';
import 'planning_revision.dart';

final planningRepositoriesProvider = Provider<PlanningRepositories>(
  (ref) => throw const RepositoryFailure(FailureKind.unauthenticated),
);
final profileProvider = FutureProvider.autoDispose<UserDocument?>(
  (ref) => loadRepository(
    () => ref.watch(planningRepositoriesProvider).profile.fetch(),
  ),
  retry: manualRepositoryRetry,
);

final planningTasks = ModeRepositoryProviders<TaskDocument>((r) => r.tasks);
final courses = ModeRepositoryProviders<CourseDocument>((r) => r.courses);
final meetings = ModeRepositoryProviders<MeetingDocument>((r) => r.meetings);
final habits = ModeRepositoryProviders<HabitDocument>((r) => r.habits);
final focusSessions = ModeRepositoryProviders<FocusDocument>((r) => r.focus);
final calendarEvents = ModeRepositoryProviders<CalendarDocument>(
  (r) => r.calendar,
);

class ModeRepositoryProviders<T extends PlanningDocument> {
  ModeRepositoryProviders(this._select);
  final ModeRepository<T> Function(PlanningRepositories) _select;
  late final repository = Provider<ModeRepository<T>>(
    (ref) => _select(ref.watch(planningRepositoriesProvider)),
  );
  late final list = FutureProvider.autoDispose.family<List<T>, TaskMode>(
    (ref, mode) => loadRepository(() => ref.watch(repository).list(mode)),
    retry: manualRepositoryRetry,
  );
  late final item = FutureProvider.autoDispose.family<T?, (TaskMode, String)>(
    (ref, key) =>
        loadRepository(() => ref.watch(repository).fetch(key.$2, key.$1)),
    retry: manualRepositoryRetry,
  );
  late final mutations = NotifierProvider.autoDispose
      .family<ModeMutations<T>, AsyncValue<WriteAcknowledgement?>, TaskMode>(
        (mode) => ModeMutations(this, mode),
        retry: manualRepositoryRetry,
      );
}

/// Null data means idle, loading means unacknowledged, non-null data means
/// acknowledged. Errors never retain a previous success receipt. No auto-replay.
abstract class AcknowledgedMutation
    extends Notifier<AsyncValue<WriteAcknowledgement?>> {
  Object _generation = Object();
  @override
  AsyncValue<WriteAcknowledgement?> build() {
    _generation = Object();
    try {
      ref.watch(planningRepositoriesProvider);
    } catch (error, stack) {
      return AsyncError(repositoryFailure(error), stack);
    }
    return const AsyncData(null);
  }

  Future<WriteAcknowledgement?> execute(
    Future<WriteAcknowledgement> Function() write,
    void Function(WriteAcknowledgement) refresh,
  ) async {
    if (state.isLoading) return null;
    final generation = _generation;
    state = const AsyncLoading();
    try {
      final acknowledgement = await write();
      if (!ref.mounted || generation != _generation) return null;
      state = AsyncData(acknowledgement);
      refresh(acknowledgement);
      return acknowledgement;
    } catch (error, stack) {
      if (ref.mounted && generation == _generation) {
        state = AsyncError(repositoryFailure(error), stack);
      }
      return null;
    }
  }
}

class ModeMutations<T extends PlanningDocument> extends AcknowledgedMutation {
  ModeMutations(this.providers, this.mode);
  final ModeRepositoryProviders<T> providers;
  final TaskMode mode;
  Future<WriteAcknowledgement?> create(T document) => _save(document, true);
  Future<WriteAcknowledgement?> update(T document) => _save(document, false);
  Future<WriteAcknowledgement?> _save(T document, bool create) => execute(
    () {
      if (document.mode != mode) {
        throw const RepositoryFailure(FailureKind.invalidData);
      }
      final repository = ref.read(providers.repository);
      return create ? repository.create(document) : repository.update(document);
    },
    (ack) {
      ref.read(planningRevisionProvider(mode).notifier).changed();
      ref.invalidate(providers.list(mode));
      ref.invalidate(providers.item((mode, ack.documentId)));
    },
  );
}

final profileMutationsProvider =
    NotifierProvider.autoDispose<
      ProfileMutations,
      AsyncValue<WriteAcknowledgement?>
    >(ProfileMutations.new, retry: manualRepositoryRetry);

class ProfileMutations extends AcknowledgedMutation {
  Future<WriteAcknowledgement?> create(UserDocument document) =>
      _save(document, true);
  Future<WriteAcknowledgement?> update(UserDocument document) =>
      _save(document, false);
  Future<WriteAcknowledgement?> _save(UserDocument document, bool create) =>
      execute(
        () {
          final repository = ref.read(planningRepositoriesProvider).profile;
          return create
              ? repository.create(document)
              : repository.update(document);
        },
        (_) {
          ref.invalidate(profileProvider);
          for (final mode in TaskMode.values) {
            ref.read(planningRevisionProvider(mode).notifier).changed();
          }
        },
      );
}
