import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task_mode.dart';
import 'habit_providers.dart';

/// Demo builds inject session storage at bootstrap. Task-only previews have
/// no calendar writer and can still display their task schedules.
final timeBlockRepositoryProvider = Provider<ModeRepository<CalendarDocument>?>(
  (ref) => ref.watch(persistentTasksEnabledProvider)
      ? ref.watch(calendarEvents.repository)
      : null,
);

typedef PersonalEvents = ({
  List<CalendarDocument> blocks,
  List<HabitDocument> habits,
});

/// Bind both sources to the same login. Only look up habits if an explicit
/// calendar interval links to one.
final personalEventSourceProvider = Provider<PersonalEventSource>((ref) {
  final blocks = ref.watch(timeBlockRepositoryProvider);
  return PersonalEventSource(
    blocks,
    blocks == null ? null : ref.watch(personalHabitRepositoryProvider),
  );
});

class PersonalEventSource {
  const PersonalEventSource(this.blocks, this.habits);
  final ModeRepository<CalendarDocument>? blocks;
  final ModeRepository<HabitDocument>? habits;

  Future<PersonalEvents> read() async {
    final repository = blocks;
    if (repository == null) {
      return (
        blocks: const <CalendarDocument>[],
        habits: const <HabitDocument>[],
      );
    }
    final events = await repository.list(TaskMode.personal);
    if (events.any((e) => e.metadata.ownerId != repository.ownerId)) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final active = events
        .where((e) => e.mode == TaskMode.personal && !e.archived)
        .toList();
    List<HabitDocument> linked = const [];
    if (active.any((e) => e.sourceType == CalendarSource.habit)) {
      if (habits?.ownerId != repository.ownerId) {
        throw const RepositoryFailure(FailureKind.forbidden);
      }
      linked = await habits!.list(TaskMode.personal);
      if (linked.any((h) => h.metadata.ownerId != repository.ownerId)) {
        throw const RepositoryFailure(FailureKind.forbidden);
      }
    }
    return (
      blocks: List<CalendarDocument>.unmodifiable(active),
      habits: linked,
    );
  }
}

final personalEventsProvider = FutureProvider.autoDispose<PersonalEvents>((
  ref,
) {
  ref.watch(planningRevisionProvider(TaskMode.personal));
  return loadRepository(ref.watch(personalEventSourceProvider).read);
}, retry: manualRepositoryRetry);

/// A single form keeps its document ID across retries, even when a server
/// acknowledgement is lost. Never overwrite an existing, different event.
class TimeBlockDraft {
  TimeBlockDraft(this.repository);
  final ModeRepository<CalendarDocument> repository;
  DocumentMetadata? _metadata;
  String? get documentId => _metadata?.id;

  static String? validateTitle(String? input) {
    final title = input?.trim() ?? '';
    if (title.isEmpty) return 'Enter a title.';
    if (title.length > 160) return 'Use at most 160 characters.';
    return null;
  }

  Future<void> create({
    required String title,
    required DateTime start,
    required DateTime end,
    required String zone,
  }) async {
    final block = CalendarDocument(
      metadata: _metadata ??= repository.newMetadata(),
      mode: TaskMode.personal,
      title: title.trim(),
      startsAt: start,
      endsAt: end,
      timeZone: zone,
    );
    try {
      await repository.create(block);
    } on RepositoryFailure catch (error) {
      if (!error.writeMayHaveCommitted && error.kind != FailureKind.conflict) {
        rethrow;
      }
      CalendarDocument? saved;
      try {
        saved = await repository.fetch(block.metadata.id, TaskMode.personal);
      } catch (_) {
        throw error;
      }
      if (saved == null ||
          saved.metadata.ownerId != repository.ownerId ||
          saved.metadata.id != block.metadata.id ||
          saved.fields.length != block.fields.length ||
          saved.fields.entries.any(
            (field) => block.fields[field.key] != field.value,
          )) {
        rethrow;
      }
    }
  }
}
