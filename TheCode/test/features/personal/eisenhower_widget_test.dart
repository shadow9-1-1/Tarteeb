import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/l10n/app_strings.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/personal/presentation/eisenhower_screen.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' show mount, router, viewport, action;
import '../../app/task_validation_test.dart' show field;
import '../../support/navigation.dart';

class _Tasks extends InMemoryTaskRepository {
  _Tasks(super.tasks);
  bool failRead = false;
  bool failWrite = false;
  Completer<void>? gate;
  int reads = 0;
  @override
  Future<List<Task>> fetchTasks(TaskMode mode) async {
    reads++;
    await gate?.future;
    if (failRead) throw const RepositoryFailure(FailureKind.network);
    return super.fetchTasks(mode);
  }

  @override
  Future<Task> setTaskStatus({
    required String id,
    required TaskMode mode,
    required TaskStatus status,
  }) async {
    if (failWrite) throw const RepositoryFailure(FailureKind.network);
    return super.setTaskStatus(id: id, mode: mode, status: status);
  }
}

void main() {
  const pending = Task(
    id: 'call',
    mode: TaskMode.personal,
    title: 'Call',
    priority: TaskPriority.high,
  );
  const old = Task(
    id: 'parcel',
    mode: TaskMode.personal,
    title: 'Parcel',
    dueDate: '2001-01-01',
  );
  const path = '/personal/eisenhower';
  Finder tile(String name) => find.byKey(ValueKey('quadrant-$name'));
  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  testWidgets(
    'Personal entry points, filtering, task detail, priority changes and Campus isolation',
    (t) async {
      viewport(t, const Size(900, 1800));
      final repo = _Tasks([
        pending,
        old,
        const Task(id: 'campus', title: 'Exam', mode: TaskMode.campus),
      ]);
      await mount(t, repo);
      await tapVisible(t, find.text('Eisenhower matrix'));
      expect(find.text('Schedule · 1'), findsOneWidget);
      expect(find.text('Delegate · 1'), findsOneWidget);
      expect(find.text('Exam'), findsNothing);
      await tapVisible(t, tile('doNow'));
      expect(find.text('No open tasks in this quadrant.'), findsOneWidget);
      await tapVisible(t, find.text('Show all quadrants'));
      await tapVisible(t, tile('schedule'));
      expect(find.text('Parcel'), findsNothing);
      await tapVisible(t, find.text('Call'));
      expect(find.text('Call'), findsOneWidget);
      expect(find.text('Edit task'), findsOneWidget);
      router(t).pop();
      await t.pumpAndSettle();
      expect(find.text('Parcel'), findsNothing);
      await tapVisible(t, tile('schedule'));
      expect(find.text('Parcel'), findsOneWidget);
      router(t).go('/personal/tasks/call/edit');
      await t.pumpAndSettle();
      await tapVisible(t, find.text('Low'));
      await t.enterText(field('Due date (optional)'), '2001-02-30');
      await tapVisible(t, action('Save changes'));
      expect(
        router(t).routeInformationProvider.value.uri.path,
        '/personal/tasks/call/edit',
      );
      await t.enterText(field('Due date (optional)'), '2001-02-28');
      await tapVisible(t, action('Save changes'));
      router(t).go('/personal');
      await t.pumpAndSettle();
      expect(find.textContaining('Delegate · 2'), findsOneWidget);
      await tapVisible(t, find.text('Eisenhower matrix'));
      expect(find.text('Delegate · 2'), findsOneWidget);
      router(t).go('/campus/tasks');
      await t.pumpAndSettle();
      expect(find.text('Eisenhower matrix'), findsNothing);
      await close(t);
    },
  );

  testWidgets(
    'failed completion keeps the row, retry removes it and offers a Personal task',
    (t) async {
      viewport(t, const Size(750, 1400));
      final repo = _Tasks([old])..failWrite = true;
      await mount(t, repo, path: path);
      await tapVisible(t, find.byType(Checkbox));
      expect(find.text('Parcel'), findsOneWidget);
      expect(find.textContaining('Your changes are not saved'), findsOneWidget);
      repo.failWrite = false;
      await tapVisible(t, find.byType(Checkbox));
      expect(find.text('No open tasks'), findsOneWidget);
      expect(
        (await repo.fetchTasks(TaskMode.personal)).single.isCompleted,
        isTrue,
      );
      await tapVisible(t, find.text('New task'));
      expect(
        router(t).routeInformationProvider.value.uri.path,
        '/personal/tasks/new',
      );
      await close(t);
    },
  );

  testWidgets(
    'loading, retry and automatic midnight rollover without another fetch',
    (t) async {
      viewport(t, const Size(750, 1400));
      var now = DateTime.utc(2028, 2, 29, 23, 59);
      final repo = _Tasks([pending.copyWith(dueDate: '2028-03-01')])
        ..gate = Completer()
        ..failRead = true;
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            taskRepositoryProvider.overrideWithValue(repo),
            appClockProvider.overrideWithValue(() => now),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: CustomScrollView(slivers: [EisenhowerScreen()]),
            ),
          ),
        ),
      );
      await t.pump();
      expect(find.text('Loading tasks'), findsOneWidget);
      repo.gate!.complete();
      await t.pumpAndSettle();
      repo.failRead = false;
      await tapVisible(t, find.text('Retry'));
      expect(find.text('Schedule · 1'), findsOneWidget);
      final reads = repo.reads;
      now = now.add(const Duration(minutes: 1));
      await t.pump(const Duration(minutes: 1));
      await t.pumpAndSettle();
      expect(find.text('Do now · 1'), findsOneWidget);
      expect(repo.reads, reads);
      await close(t);
    },
  );

  testWidgets('large Arabic text, RTL and a long title fit a narrow phone', (
    t,
  ) async {
    viewport(t, const Size(320, 800), 2);
    final title = 'قراءة ' * 24;
    final repo = _Tasks([pending.copyWith(title: title)]);
    await t.pumpWidget(
      ProviderScope(
        overrides: [taskRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: appLocales,
          localizationsDelegates: appDelegates,
          home: Scaffold(body: CustomScrollView(slivers: [EisenhowerScreen()])),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('مصفوفة أيزنهاور'), findsOneWidget);
    await t.scrollUntilVisible(
      tile('doNow'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(Directionality.of(t.element(tile('doNow'))), TextDirection.rtl);
    await t.scrollUntilVisible(
      find.text(title),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await close(t);
  });
}
