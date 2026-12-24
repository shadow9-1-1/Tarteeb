import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/application/quick_note_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' show router, viewport;
import '../../support/navigation.dart';

class _Notes extends InMemoryQuickNoteRepository {
  _Notes(InMemoryTaskRepository tasks)
    : super('alice', tasks, () => DateTime.utc(2028, 2, 29, 23, 59));
  bool readError = false, writeError = false;
  Completer<void>? gate;
  int attempts = 0;

  @override
  Future<List<QuickNoteDocument>> list(TaskMode mode) async {
    if (readError) throw const RepositoryFailure(FailureKind.network);
    return super.list(mode);
  }

  @override
  Future<WriteAcknowledgement> create(QuickNoteDocument document) async {
    attempts++;
    await gate?.future;
    if (writeError) throw const RepositoryFailure(FailureKind.network);
    return super.create(document);
  }
}

void main() {
  const paint = Task(
    id: 'paint',
    title: 'Paint',
    mode: TaskMode.personal,
    notes: 'Unchanged',
  );
  late InMemoryTaskRepository tasks;
  late _Notes notes;
  setUp(() {
    tasks = InMemoryTaskRepository(const [
      paint,
      Task(id: 'exam', title: 'Exam', mode: TaskMode.campus),
    ]);
    notes = _Notes(tasks);
  });

  Future<void> mount(WidgetTester t, [String path = '/personal/notes']) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
    final nav = testNavigation(auth: TestAuthSession(authenticated: true));
    await nav.initialize();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          quickNoteRepositoryProvider.overrideWithValue(notes),
        ],
        child: TarteebApp(
          navigation: nav,
          initialLocation: path,
          demoAccessEnabled: true,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) =>
      tapVisible(t, find.text(label).last);
  final field = find.byType(TextFormField);

  testWidgets(
    'FR-P15 create independently, choose a Personal task, reload and follow the link',
    (t) async {
      viewport(t, const Size(900, 1400));
      await mount(t, '/personal');
      await openTool(t, 'Quick notes');
      expect(find.text('No quick notes yet'), findsOneWidget);
      await tap(t, 'New note');
      await t.enterText(field, '  Tea  ');
      await tap(t, 'Save note');
      expect(find.text('Tea'), findsOneWidget);
      expect(find.text('Independent note'), findsOneWidget);
      expect(find.textContaining('2028-02-29 23:59'), findsOneWidget);
      await tap(t, 'New note');
      await t.enterText(field, 'Buy brushes');
      await tap(t, 'No task');
      expect(find.text('Exam'), findsNothing);
      await tap(t, 'Paint');
      await tap(t, 'Save note');
      await mount(t);
      expect(find.text('Tea'), findsOneWidget);
      expect(find.text('Buy brushes'), findsOneWidget);
      await tap(t, 'Paint');
      expect(find.text('Unchanged'), findsOneWidget);
      await tap(t, 'Notes for this task');
      expect(find.text('Tea'), findsNothing);
      expect(find.text('Buy brushes'), findsOneWidget);
      await tap(t, 'Edit note');
      await tap(t, 'Paint');
      await tap(t, 'No task');
      expect(find.textContaining('After saving'), findsOneWidget);
      await tap(t, 'Cancel');
      await tap(t, 'New note');
      await t.enterText(field, 'Bring rolls');
      await tap(t, 'Save note');
      expect(
        (await notes.list(TaskMode.personal)).where((n) => n.taskId == 'paint'),
        hasLength(2),
      );
      router(t).go('/personal');
      await t.pumpAndSettle();
      await openTool(t, 'Quick notes');
      expect(find.text('Bring rolls'), findsOneWidget);
      router(t).go('/campus/tasks/exam');
      await t.pumpAndSettle();
      expect(find.text('Notes for this task'), findsNothing);
      expect(find.text('Buy brushes'), findsNothing);
    },
  );

  testWidgets(
    'load retry, validation, busy state, failed save retains draft, cancel discards',
    (t) async {
      viewport(t, const Size(800, 1200));
      notes.readError = true;
      await mount(t);
      notes.readError = false;
      await tap(t, 'Retry');
      await tap(t, 'New note');
      await t.enterText(field, '   ');
      await tap(t, 'Save note');
      expect(find.text('Enter a note.'), findsOneWidget);
      expect(notes.attempts, 0);
      await t.enterText(field, 'Retry this');
      notes.gate = Completer<void>();
      notes.writeError = true;
      await tap(t, 'Save note');
      expect(find.text('Saving…'), findsOneWidget);
      await t.tap(find.text('Saving…'));
      expect(notes.attempts, 1);
      notes.gate!.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('Reconnect'), findsOneWidget);
      expect(t.widget<TextFormField>(field).controller!.text, 'Retry this');
      notes.writeError = false;
      await tap(t, 'Save note');
      await tap(t, 'New note');
      await t.enterText(field, 'discard');
      await tap(t, 'Cancel');
      expect((await notes.list(TaskMode.personal)).single.body, 'Retry this');
    },
  );

  testWidgets(
    'removed task leaves readable text that can be detached on a narrow screen',
    (t) async {
      viewport(t, const Size(340, 900), 1.8);
      await notes.create(
        QuickNoteDocument(
          metadata: notes.newMetadata(),
          body: 'Still here',
          taskId: 'paint',
        ),
      );
      await tasks.deleteTask(paint);
      await mount(t);
      await t.scrollUntilVisible(
        find.text('Edit note'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('Linked task unavailable'), findsOneWidget);
      await tap(t, 'Edit note');
      await tap(t, 'Task unavailable');
      await tap(t, 'No task');
      await tap(t, 'Save note');
      expect((await notes.list(TaskMode.personal)).single.taskId, isNull);
      expect(find.text('Still here'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
