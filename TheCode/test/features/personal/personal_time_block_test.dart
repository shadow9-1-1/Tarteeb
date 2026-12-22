import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/application/time_block_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/personal/domain/personal_day.dart';
import 'package:tarteeb/features/personal/domain/personal_planner.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

class LostReceipt extends InMemoryTimeBlockRepository {
  LostReceipt() : super('alice');
  @override
  Future<WriteAcknowledgement> create(CalendarDocument document) async {
    await super.create(document);
    throw const RepositoryFailure(
      FailureKind.timeout,
      writeMayHaveCommitted: true,
    );
  }
}

void main() {
  final start = DateTime.utc(2028, 2, 29, 21);
  final midnight = DateTime.utc(2028, 2, 29, 22);
  const zone = 'Africa/Cairo';

  test('title and endpoints must satisfy the calendar schema', () async {
    expect(TimeBlockDraft.validateTitle('  '), isNotNull);
    expect(TimeBlockDraft.validateTitle(' ${'a' * 160} '), isNull);
    expect(TimeBlockDraft.validateTitle('a' * 161), isNotNull);
    final repo = InMemoryTimeBlockRepository('alice');
    for (final (title, end) in [
      ('  ', midnight),
      ('a' * 161, midnight),
      ('Run', start),
      ('Run', start.subtract(const Duration(minutes: 1))),
    ]) {
      await expectLater(
        TimeBlockDraft(repo)
            .create(title: title, start: start, end: end, zone: zone),
        throwsFormatException,
      );
    }
    expect(await repo.list(TaskMode.personal), isEmpty);
  });

  test(
    'lost receipt and retries reconcile the same owner and fields only',
    () async {
      final repo = LostReceipt();
      final draft = TimeBlockDraft(repo);
      Future<void> submit(String title) =>
          draft.create(title: title, start: start, end: midnight, zone: zone);
      await submit('  Read  ');
      await submit('Read');
      await expectLater(submit('Different'), throwsA(isA<RepositoryFailure>()));
      final saved = (await repo.list(TaskMode.personal)).single;
      expect(saved.title, 'Read');
      expect(saved.sourceType, isNull);
      expect(saved.metadata.ownerId, 'alice');
      expect(saved.timeZone, zone);
      expect(await repo.list(TaskMode.campus), isEmpty);
      await expectLater(
        InMemoryTimeBlockRepository('bob').create(saved),
        throwsA(isA<RepositoryFailure>()),
      );
    },
  );

  test('planner merges tasks and blocks, counts overnight entries once and respects local midnight', () {
    CalendarDocument block(
      String id, {
      TaskMode mode = TaskMode.personal,
      bool archived = false,
      bool linked = false,
      DateTime? end,
    }) => CalendarDocument(
      metadata: DocumentMetadata(id: id, ownerId: 'alice'),
      mode: mode,
      title: id,
      archived: archived,
      startsAt: start,
      endsAt: end ?? midnight,
      timeZone: zone,
      sourceType: linked ? CalendarSource.task : null,
      sourceId: linked ? 't' : null,
    );
    final blocks = [
      block('overnight', end: midnight.add(const Duration(minutes: 1))),
      block('midnight'),
      block('hidden', archived: true),
      block('campus', mode: TaskMode.campus),
      block('linked', linked: true),
    ];
    final task = Task(
      id: 't',
      title: 'Task',
      mode: TaskMode.personal,
      startsAt: start.subtract(const Duration(minutes: 1)),
      endsAt: midnight,
    );
    final plan = PersonalPlanner.compute(
      [task],
      CalendarSelection(start, view: CalendarView.week),
      zone,
      blocks: blocks,
    );
    expect(plan.days[1].entries.map((e) => e.key), [
      'task/t',
      'block/midnight',
      'block/overnight',
    ]);
    expect(plan.days[2].entries.single.key, 'block/overnight');
    expect(plan.blockCount, 2);
    expect(plan.scheduledCount, 1);
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: zone,
      calendar: blocks,
    );
    expect(
      PersonalDayCalculator.compute(records, midnight).events.single.title,
      'overnight',
    );
    expect(
      PersonalDayCalculator.compute(
        records,
        midnight,
        timeZone: 'UTC',
      ).events.length,
      2,
    );
    for (final view in CalendarView.values) {
      final page = CalendarCalculator.compute(
        records,
        TaskMode.personal,
        CalendarSelection(DateTime.utc(2028, 3, 1), view: view),
      );
      expect(
        page.days
            .singleWhere((d) => d.key == '2028-03-01')
            .entries
            .single
            .title,
        'overnight',
      );
    }
  });
}
