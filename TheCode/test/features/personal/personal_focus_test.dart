import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:tarteeb/features/personal/application/personal_focus_providers.dart';
import 'package:tarteeb/features/personal/data/preferences_personal_focus_repository.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/focus.dart';
import '../../support/personal_focus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;
  late MemoryFocusTimers timers;
  late MemoryFocusHistory history;
  late InMemoryTaskRepository tasks;
  late PersonalFocusActions actions;
  late FocusTimerViewModel model;
  setUp(() async {
    now = DateTime.utc(2026, 12, 4, 21, 59, 30);
    timers = MemoryFocusTimers();
    history = MemoryFocusHistory();
    tasks = InMemoryTaskRepository([
      const Task(
        id: 'personal',
        title: 'Read a chapter',
        mode: TaskMode.personal,
      ),
      const Task(
        id: 'done',
        title: 'Done',
        mode: TaskMode.personal,
        isCompleted: true,
      ),
      const Task(id: 'campus', title: 'Class', mode: TaskMode.campus),
    ]);
    actions = PersonalFocusActions(tasks, history, () {});
    model = FocusTimerViewModel(
      timers,
      clock: () => now,
      linkTask: actions.link,
      saveSession: actions.save,
    );
    addTearDown(model.dispose);
    await model.configure('alice');
  });
  Future<void> start() => model.start(
    TaskMode.personal,
    FocusPhase.focus,
    FocusSettings(sessionMinutes: 2),
    taskId: 'personal',
  );
  test('manual start, pause, resume and early finish record active seconds and original task', () async {
    await start();
    final id = model.state.timer!.taskLink!.sessionId;
    now = now.add(const Duration(seconds: 30));
    await model.pause();
    now = now.add(const Duration(hours: 1));
    await model.resume();
    now = now.add(const Duration(seconds: 40));
    await model.finish();
    expect(history.records.length, 1);
    final saved = history.records[id]!;
    expect(saved.durationSeconds, 70);
    expect(saved.taskId, 'personal');
    expect(saved.endedAt.difference(saved.startedAt).inSeconds, 3670);
    expect(model.state.timer!.recorded, true);
    expect(
      (await tasks.fetchTasks(TaskMode.personal)).first.isCompleted,
      false,
    );
    expect(
      DashboardCalculator.compute(
        PlanningRecords(
          ownerId: 'alice',
          timeZone: 'Africa/Cairo',
          focus: [saved],
        ),
        TaskMode.personal,
        now,
      ).focusMinutes,
      1,
    );
    expect(
      DashboardCalculator.compute(
        PlanningRecords(ownerId: 'alice', timeZone: 'UTC', focus: [saved]),
        TaskMode.campus,
        now,
      ).focusMinutes,
      0,
    );
  });
  test(
    'natural expiry after process recreation records at the deadline once',
    () async {
      await start();
      final deadline = model.state.timer!.deadline!;
      now = now.add(const Duration(days: 2));
      final restored = FocusTimerViewModel(
        timers,
        clock: () => now,
        linkTask: actions.link,
        saveSession: actions.save,
      );
      addTearDown(restored.dispose);
      await restored.configure('alice');
      expect(history.records.values.single.endedAt, deadline);
      expect(history.records.values.single.durationSeconds, 120);
      await restored.configure('alice', reload: true);
      expect(history.records.length, 1);
    },
  );
  test('failed history write keeps one durable receipt and blocks replacement until retry', () async {
    await start();
    now = now.add(const Duration(seconds: 7));
    history.failWrite = true;
    await model.finish();
    final id = model.state.timer!.taskLink!.sessionId;
    expect(model.state.timer!.pendingRecord, true);
    await start();
    expect(model.state.timer!.taskLink!.sessionId, id);
    history.failWrite = false;
    await model.retrySession();
    await model.retrySession();
    expect(history.records.length, 1);
    expect(history.records.values.single.durationSeconds, 7);
  });
  test(
    'uncertain acknowledgement reconciles an already committed record',
    () async {
      await start();
      now = now.add(const Duration(seconds: 3));
      history.loseAcknowledgement = true;
      await model.finish();
      expect(model.state.timer!.recorded, true);
      expect(history.records.length, 1);
    },
  );
  test(
    'completed, missing and Campus tasks cannot start; no task is changed',
    () async {
      for (final id in ['done', 'missing', 'campus']) {
        await model.start(
          TaskMode.personal,
          FocusPhase.focus,
          FocusSettings.defaults,
          taskId: id,
        );
        expect(model.state.timer, isNull);
        expect(model.state.message, isNotNull);
      }
      await model.start(
        TaskMode.campus,
        FocusPhase.focus,
        FocusSettings.defaults,
        taskId: 'personal',
      );
      expect(model.state.timer, isNull);
    },
  );
  test('subsecond sessions are not rounded up; breaks and legacy timers have no task history', () async {
    await start();
    now = now.add(const Duration(milliseconds: 800));
    await model.finish();
    expect(history.records, isEmpty);
    expect(model.state.timer!.recorded, true);
    await model.start(
      TaskMode.personal,
      FocusPhase.shortBreak,
      FocusSettings.defaults,
    );
    now = now.add(const Duration(minutes: 1));
    await model.finish();
    expect(history.records, isEmpty);
  });
  test(
    'late start validation cannot save a timer into another login',
    () async {
      final gate = Completer<FocusTaskLink>();
      final delayed = FocusTimerViewModel(
        timers,
        clock: () => now,
        linkTask: (_, _) => gate.future,
        saveSession: actions.save,
      );
      addTearDown(delayed.dispose);
      await delayed.configure('alice');
      final starting = delayed.start(
        TaskMode.personal,
        FocusPhase.focus,
        FocusSettings.defaults,
        taskId: 'personal',
      );
      await Future<void>.delayed(Duration.zero);
      final switching = delayed.configure('bob');
      gate.complete(
        FocusTaskLink(sessionId: 'late', taskId: 'personal', title: 'Read'),
      );
      await starting;
      await switching;
      expect(delayed.state.owner, 'bob');
      expect(delayed.state.timer, isNull);
      expect(timers.records, isEmpty);
    },
  );
  test('linked timer JSON and demo history survive recreation; owner/environment remain separate', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final repository = PreferencesPersonalFocusRepository(
      ownerId: 'alice',
      namespace: 'focus-test',
    );
    final service = PersonalFocusActions(tasks, repository, () {});
    final link = await service.link('alice', 'personal');
    final timer =
        FocusTimer.start(
              owner: 'alice',
              mode: TaskMode.personal,
              phase: FocusPhase.focus,
              settings: FocusSettings.defaults,
              now: now,
              taskLink: link,
            )
            .pause(now.add(const Duration(seconds: 5)))
            .finish(now.add(const Duration(seconds: 50)));
    final restored = FocusTimer.fromJson(
      jsonDecode(jsonEncode(timer.toJson())) as Map<String, dynamic>,
    );
    expect(restored.focusedMilliseconds, 5000);
    await service.save(restored);
    await service.save(restored);
    expect(
      (await PreferencesPersonalFocusRepository(
        ownerId: 'alice',
        namespace: 'focus-test',
      ).list(TaskMode.personal)).single.durationSeconds,
      5,
    );
    expect(
      await PreferencesPersonalFocusRepository(
        ownerId: 'bob',
        namespace: 'focus-test',
      ).list(TaskMode.personal),
      isEmpty,
    );
    expect(
      await PreferencesPersonalFocusRepository(
        ownerId: 'alice',
        namespace: 'other',
      ).list(TaskMode.personal),
      isEmpty,
    );
    expect(await repository.list(TaskMode.campus), isEmpty);
  });
}
