import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/application/quick_note_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

class _LostAck extends InMemoryQuickNoteRepository {
  _LostAck(super.ownerId, super.tasks, super.clock);
  @override
  Future<WriteAcknowledgement> create(QuickNoteDocument document) async {
    await super.create(document);
    throw const RepositoryFailure(
      FailureKind.timeout,
      writeMayHaveCommitted: true,
    );
  }
}

void main() {
  const paint = Task(id: 'paint', title: 'Paint', mode: TaskMode.personal);
  final meta = DocumentMetadata(id: 'n', ownerId: 'alice');
  QuickNoteDocument note(String text, {String? task}) =>
      QuickNoteDocument(metadata: meta, body: text, taskId: task);

  test(
    'FR-P15 trims the edges, preserves lines and validates Personal links',
    () {
      final draft = note('  One\nTwo  ');
      expect(draft.body, 'One\nTwo');
      expect(draft.links, isEmpty);
      expect(note('Hi', task: 'paint').links.single, (
        kind: DocumentKind.task,
        id: 'paint',
      ));
      for (final invalid in ['  \n ', 'x' * 10001]) {
        expect(() => note(invalid), throwsFormatException);
      }
      expect(
        () => note('x', task: 'users/bob/tasks/id'),
        throwsFormatException,
      );
      expect(
        () => PlanningDocument.fromFields(meta, DocumentKind.quickNote, {
          ...draft.fields,
          'mode': 'campus',
        }),
        throwsFormatException,
      );
    },
  );

  test('owner, task mode, task removal and stale edits are checked', () async {
    final tasks = InMemoryTaskRepository(const [
      paint,
      Task(id: 'exam', title: 'Exam', mode: TaskMode.campus),
    ]);
    var time = DateTime.utc(2028, 2, 29, 23, 59);
    final repo = InMemoryQuickNoteRepository('alice', tasks, () => time);
    final rejected = throwsA(isA<RepositoryFailure>());
    await expectLater(
      saveQuickNote(
        repo,
        QuickNoteDocument(
          metadata: DocumentMetadata(id: 'other', ownerId: 'bob'),
          body: 'foreign',
        ),
      ),
      rejected,
    );
    await expectLater(saveQuickNote(repo, note('a', task: 'exam')), rejected);
    await saveQuickNote(repo, note('sketch', task: 'paint'));
    final stored = (await repo.list(TaskMode.personal)).single;
    await tasks.deleteTask(paint);
    expect((await repo.list(TaskMode.personal)).single.body, 'sketch');
    expect(await repo.list(TaskMode.campus), isEmpty);
    await expectLater(
      saveQuickNote(
        repo,
        QuickNoteDocument(
          metadata: repo.newMetadata(),
          body: 'late',
          taskId: 'paint',
        ),
      ),
      rejected,
    );
    time = time.add(const Duration(minutes: 2));
    await saveQuickNote(
      repo,
      QuickNoteDocument(metadata: stored.metadata, body: 'keep'),
    );
    final detached = (await repo.list(TaskMode.personal)).single;
    expect(detached.taskId, isNull);
    expect(detached.metadata.createdAt, stored.metadata.createdAt);
    expect(detached.metadata.updatedAt, time);
    await expectLater(
      saveQuickNote(
        repo,
        QuickNoteDocument(metadata: stored.metadata, body: 'stale'),
      ),
      rejected,
    );
  });

  test(
    'uncertain creation and retry produce exactly one matching note',
    () async {
      final repo = _LostAck(
        'alice',
        InMemoryTaskRepository(const []),
        DateTime.now,
      );
      await saveQuickNote(repo, note('book'));
      await saveQuickNote(repo, note('book'));
      await expectLater(
        saveQuickNote(repo, note('different')),
        throwsA(isA<RepositoryFailure>()),
      );
      expect((await repo.list(TaskMode.personal)).single.body, 'book');
    },
  );

  test(
    'only Personal destinations restore the task filter and never draft text',
    () {
      expect(
        AppRoutes.destination('/personal/notes?task=paint&body=private'),
        '/personal/notes?task=paint',
      );
      expect(
        AppRoutes.destination('/personal/notes?task=bad%2Fid'),
        '/personal/notes',
      );
      expect(AppRoutes.destination('/campus/notes'), isNull);
    },
  );
}
