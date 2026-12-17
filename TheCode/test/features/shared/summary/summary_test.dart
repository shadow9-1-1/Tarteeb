import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/summary/domain/productivity_summary.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

Task completed(String id, DateTime? date) => Task(
  id: id,
  title: id,
  mode: TaskMode.campus,
  status: TaskStatus.completed,
  completedAt: date,
  dueDate: '2020-01-01',
);
FocusDocument session(
  String id,
  DateTime ended,
  int seconds, {
  bool archived = false,
}) => FocusDocument(
  metadata: DocumentMetadata(id: id, ownerId: 'alice'),
  mode: TaskMode.campus,
  startedAt: ended.subtract(const Duration(hours: 2)),
  endedAt: ended,
  durationSeconds: seconds,
  archived: archived,
);
SummaryRecords records({
  List<Task> tasks = const [],
  List<FocusDocument> sessions = const [],
  String zone = 'Africa/Cairo',
}) => SummaryRecords(
  ownerId: 'alice',
  mode: TaskMode.campus,
  timeZone: zone,
  tasks: tasks,
  sessions: sessions,
);

void main() {
  test('inclusive local completion dates and recorded seconds, never deadline or elapsed time', () {
    final summary = ProductivitySummary.compute(
      records(
        tasks: [
          completed('first', DateTime.utc(2026, 12, 14, 22)),
          completed('last', DateTime.utc(2026, 12, 15, 21, 59, 59)),
          completed('outside', DateTime.utc(2026, 12, 15, 22)),
          completed('legacy', null),
          const Task(id: 'open', title: 'Open', mode: TaskMode.campus),
        ],
        sessions: [
          session('cross-midnight', DateTime.utc(2026, 12, 14, 22, 10), 61),
          session('paused', DateTime.utc(2026, 12, 15, 12), 125),
          session('next-day', DateTime.utc(2026, 12, 15, 22), 90),
          session(
            'archived',
            DateTime.utc(2026, 12, 15, 12),
            600,
            archived: true,
          ),
        ],
      ),
      const SummaryRange('2026-12-15', '2026-12-15'),
    );
    expect(summary.completedTasks.map((task) => task.id), ['last', 'first']);
    expect(summary.undatedCompletedTasks, 1);
    expect(summary.focusSeconds, 186);
    expect(summary.focusTimeLabel, '0h 3m 6s');
    expect(summary.focusSessions, hasLength(2));
    expect(() => summary.completedTasks.clear(), throwsUnsupportedError);
  });
  test(
    'DST boundaries use calendar midnights and time zone changes recalculate',
    () {
      final data = records(
        zone: 'America/New_York',
        tasks: [
          completed('start', DateTime.utc(2026, 3, 8, 5)),
          completed('last', DateTime.utc(2026, 3, 9, 3, 59)),
          completed('outside', DateTime.utc(2026, 3, 9, 4)),
        ],
      );
      const range = SummaryRange('2026-03-08', '2026-03-08');
      expect(
        ProductivitySummary.compute(data, range).completedTasks,
        hasLength(2),
      );
      expect(
        ProductivitySummary.compute(
          data,
          range,
          timeZone: 'UTC',
        ).completedTasks,
        hasLength(1),
      );
    },
  );
  test(
    'empty, future, reversed, partial and malformed ranges and URL restoration',
    () {
      expect(
        ProductivitySummary.compute(
          records(),
          const SummaryRange('2090-01-01', '2090-01-31'),
        ).isEmpty,
        isTrue,
      );
      for (final range in [
        const SummaryRange('', '2026-12-15'),
        const SummaryRange('2026-02-30', '2026-03-01'),
        const SummaryRange('2026-12-16', '2026-12-15'),
      ]) {
        expect(range.error, isNotNull);
        expect(
          () => ProductivitySummary.compute(records(), range),
          throwsFormatException,
        );
      }
      const range = SummaryRange('2026-12-01', '2026-12-15');
      expect(
        SummaryRange.parse(
          Uri.parse(range.location(TaskMode.personal)).queryParameters,
        ),
        range,
      );
      expect(
        AppRoutes.destination('${range.location(TaskMode.personal)}&extra=1'),
        range.location(TaskMode.personal),
      );
      expect(
        AppRoutes.destination('https://example.com/personal/summary'),
        isNull,
      );
      expect(
        SummaryRange.lastSevenDays(
          DateTime.utc(2026, 12, 14, 23),
          'Africa/Cairo',
        ),
        const SummaryRange('2026-12-09', '2026-12-15'),
      );
    },
  );
  test('records reject wrong owner, wrong mode and duplicated receipts', () {
    final focus = session('id', DateTime.utc(2026, 12, 15), 30);
    expect(() => records(sessions: [focus, focus]), throwsFormatException);
    expect(
      () => SummaryRecords(
        ownerId: 'bob',
        mode: TaskMode.campus,
        timeZone: 'UTC',
        tasks: [],
        sessions: [focus],
      ),
      throwsFormatException,
    );
    expect(
      () => records(
        tasks: [
          const Task(
            id: 'personal',
            title: 'Personal',
            mode: TaskMode.personal,
          ),
        ],
      ),
      throwsFormatException,
    );
  });
  test('completion timestamps survive edits and retries, clear on reopen, and refresh on recompletion', () async {
    var now = DateTime.utc(2026, 12, 15, 10);
    final repository = InMemoryTaskRepository([], clock: () => now);
    final task = await repository.createTask(
      mode: TaskMode.campus,
      title: 'Done',
      status: TaskStatus.completed,
    );
    expect(task.completedAt, now);
    now = now.add(const Duration(days: 1));
    final edit = await repository.updateTask(
      task.copyWith(title: 'Renamed', completedAt: now),
    );
    expect(edit.completedAt, task.completedAt);
    expect(
      (await repository.setTaskStatus(
        id: task.id,
        mode: task.mode,
        status: TaskStatus.completed,
      )).completedAt,
      task.completedAt,
    );
    expect(
      (await repository.setTaskStatus(
        id: task.id,
        mode: task.mode,
        status: TaskStatus.toDo,
      )).completedAt,
      isNull,
    );
    expect(
      (await repository.setTaskStatus(
        id: task.id,
        mode: task.mode,
        status: TaskStatus.completed,
      )).completedAt,
      now,
    );
    final byEditor = await repository.createTask(
      mode: TaskMode.personal,
      title: 'Editor',
    );
    expect(
      (await repository.updateTask(
        byEditor.copyWith(status: TaskStatus.completed),
      )).completedAt,
      now,
    );
  });
  test(
    'additive completion field decodes legacy data and validates timestamps',
    () {
      final document = TaskDocument(
        metadata: DocumentMetadata(id: 'task', ownerId: 'alice'),
        mode: TaskMode.campus,
        title: 'Old task',
        status: TaskStatus.completed,
      );
      final wire = DocumentCodecs.tasks.toFirestore(document);
      expect(
        DocumentCodecs.tasks
            .fromFirestore('task', 'alice', wire, hasPendingWrites: true)
            .completedAt,
        isNull,
      );
      final dated = TaskDocument(
        metadata: document.metadata,
        mode: TaskMode.campus,
        title: document.title,
        status: TaskStatus.completed,
        completedAt: DateTime.utc(2026, 12, 15),
      );
      expect(
        DocumentCodecs.tasks
            .fromFirestore(
              'task',
              'alice',
              DocumentCodecs.tasks.toFirestore(dated),
              hasPendingWrites: true,
            )
            .toDomain()
            .completedAt,
        dated.completedAt,
      );
      expect(
        () => TaskDocument(
          metadata: document.metadata,
          mode: TaskMode.campus,
          title: 'Invalid',
          completedAt: DateTime.utc(2026),
        ),
        throwsFormatException,
      );
      expect(
        () => DocumentCodecs.tasks.fromFirestore('task', 'alice', {
          ...wire,
          'completedAt': 'bad',
        }, hasPendingWrites: true),
        throwsFormatException,
      );
    },
  );
}
