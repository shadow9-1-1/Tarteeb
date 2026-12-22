import 'dart:math';

import '../../planning/domain/planning_document.dart';
import '../../settings/domain/app_settings.dart';
import '../../tasks/domain/task_mode.dart';

enum FocusPhase { focus, shortBreak, longBreak }

enum TimerStatus { running, paused, finished }

extension FocusPhaseDescription on FocusPhase {
  String get label => switch (this) {
    FocusPhase.focus => 'Focus',
    FocusPhase.shortBreak => 'Short break',
    FocusPhase.longBreak => 'Long break',
  };
  int minutes(FocusSettings settings) => switch (this) {
    FocusPhase.focus => settings.sessionMinutes,
    FocusPhase.shortBreak => settings.shortBreakMinutes,
    FocusPhase.longBreak => settings.longBreakMinutes,
  };
}

/// A running timer is a UTC deadline, never an accumulated number of UI ticks.
/// Pausing captures milliseconds so repeated pause/resume does not lose time.
class FocusTimer {
  FocusTimer._({
    required this.owner,
    required this.mode,
    required this.phase,
    required this.status,
    required this.durationMilliseconds,
    required this.remainingMilliseconds,
    this.deadline,
    this.taskLink,
    this.studyLink,
    this.sessionId,
    this.startedAt,
    this.endedAt,
    this.focusedMilliseconds,
    this.recorded = false,
  });

  factory FocusTimer.start({
    required String owner,
    required TaskMode mode,
    required FocusPhase phase,
    required FocusSettings settings,
    required DateTime now,
    FocusTaskLink? taskLink,
    FocusStudyLink? studyLink,
    String? sessionId,
  }) {
    if (owner.trim().isEmpty) throw ArgumentError('An owner is required.');
    if (taskLink != null &&
        (mode != TaskMode.personal || phase != FocusPhase.focus)) {
      throw ArgumentError('Task focus is Personal-only.');
    }
    if (studyLink != null &&
        (mode != TaskMode.campus || phase != FocusPhase.focus)) {
      throw ArgumentError('Study sessions require Campus focus.');
    }
    final duration = Duration(
      minutes: studyLink?.minutes ?? phase.minutes(settings),
    );
    final receipt = phase != FocusPhase.focus
        ? null
        : taskLink?.sessionId ??
              sessionId ??
              'focus-${List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
    if (receipt != null) validateDocumentId(receipt);
    return FocusTimer._(
      owner: owner,
      mode: mode,
      phase: phase,
      status: TimerStatus.running,
      durationMilliseconds: duration.inMilliseconds,
      remainingMilliseconds: duration.inMilliseconds,
      deadline: now.toUtc().add(duration),
      taskLink: taskLink,
      studyLink: studyLink,
      sessionId: receipt,
      startedAt: receipt == null ? null : now.toUtc(),
    );
  }

  final String owner;
  final TaskMode mode;
  final FocusPhase phase;
  final TimerStatus status;
  final int durationMilliseconds, remainingMilliseconds;
  final DateTime? deadline;
  final FocusTaskLink? taskLink;
  final FocusStudyLink? studyLink;
  final String? sessionId;
  final DateTime? startedAt, endedAt;
  final int? focusedMilliseconds;
  final bool recorded;
  bool get pendingRecord =>
      sessionId != null && status == TimerStatus.finished && !recorded;

  DateTime? get _segmentStart =>
      deadline?.subtract(Duration(milliseconds: remainingMilliseconds));

  /// Even after a clock rollback, restoration cannot predate saved progress.
  DateTime? get earliestRestoreTime => switch (status) {
    TimerStatus.running => _segmentStart,
    TimerStatus.paused => startedAt?.add(
      Duration(milliseconds: durationMilliseconds - remainingMilliseconds),
    ),
    TimerStatus.finished => endedAt,
  };

  Duration remainingAt(DateTime now) {
    final start = _segmentStart;
    // Truncate elapsed time, so a fractional millisecond cannot expire early
    // or turn a subsecond finish into a recorded second.
    final elapsed = start == null
        ? 0
        : now.toUtc().difference(start).inMilliseconds;
    return Duration(
      milliseconds:
          remainingMilliseconds - elapsed.clamp(0, remainingMilliseconds),
    );
  }

  FocusTimer at(DateTime now) =>
      status == TimerStatus.running && remainingAt(now) == Duration.zero
      ? finish(deadline)
      : this;

  FocusTimer pause(DateTime now) {
    final current = at(now);
    if (current.status != TimerStatus.running) return current;
    return _copy(
      status: TimerStatus.paused,
      remaining: remainingAt(now).inMilliseconds,
    );
  }

  FocusTimer resume(DateTime now) => status != TimerStatus.paused
      ? at(now)
      : _copy(
          status: TimerStatus.running,
          remaining: remainingMilliseconds,
          deadline: now.toUtc().add(
            Duration(milliseconds: remainingMilliseconds),
          ),
        );

  FocusTimer finish([DateTime? now]) {
    if (status == TimerStatus.finished) return this;
    if (sessionId == null) {
      return _copy(status: TimerStatus.finished, remaining: 0);
    }
    if (now == null) {
      throw ArgumentError('Focus sessions require an end time.');
    }
    final end = status == TimerStatus.running && !now.isBefore(deadline!)
        ? deadline!
        : now.toUtc();
    final safeEnd = end.isBefore(startedAt!) ? startedAt! : end;
    final elapsed = (durationMilliseconds - remainingAt(safeEnd).inMilliseconds)
        .clamp(0, safeEnd.difference(startedAt!).inMilliseconds);
    return _copy(
      status: TimerStatus.finished,
      remaining: 0,
      endedAt: safeEnd,
      focusedMilliseconds: elapsed,
    );
  }

  FocusTimer markRecorded() => _copy(
    status: status,
    remaining: remainingMilliseconds,
    deadline: deadline,
    recorded: true,
  );

  FocusTimer _copy({
    required TimerStatus status,
    required int remaining,
    DateTime? deadline,
    DateTime? endedAt,
    int? focusedMilliseconds,
    bool? recorded,
  }) => FocusTimer._(
    owner: owner,
    mode: mode,
    phase: phase,
    status: status,
    durationMilliseconds: durationMilliseconds,
    remainingMilliseconds: remaining,
    deadline: deadline,
    taskLink: taskLink,
    studyLink: studyLink,
    sessionId: sessionId,
    startedAt: startedAt,
    endedAt: endedAt ?? this.endedAt,
    focusedMilliseconds: focusedMilliseconds ?? this.focusedMilliseconds,
    recorded: recorded ?? this.recorded,
  );

  Map<String, Object?> toJson() => {
    'owner': owner,
    'mode': mode.name,
    'phase': phase.name,
    'status': status.name,
    'durationMs': durationMilliseconds,
    'remainingMs': remainingMilliseconds,
    'deadline': deadline?.toIso8601String(),
    if (taskLink != null)
      'taskSession': {
        'id': taskLink!.sessionId,
        'taskId': taskLink!.taskId,
        'title': taskLink!.title,
        'startedAt': startedAt!.toIso8601String(),
        'endedAt': endedAt?.toIso8601String(),
        'focusedMs': focusedMilliseconds,
        'recorded': recorded,
      },
    if (sessionId != null && taskLink == null)
      'session': {
        'id': sessionId,
        if (studyLink != null)
          'study': {
            'id': studyLink!.id,
            'courseId': studyLink!.courseId,
            'courseLabel': studyLink!.courseLabel,
          },
        'startedAt': startedAt!.toIso8601String(),
        'endedAt': endedAt?.toIso8601String(),
        'focusedMs': focusedMilliseconds,
        'recorded': recorded,
      },
  };

  factory FocusTimer.fromJson(Map<String, dynamic> json) {
    final owner = json['owner'] as String;
    final mode = TaskMode.values.byName(json['mode'] as String);
    final phase = FocusPhase.values.byName(json['phase'] as String);
    final status = TimerStatus.values.byName(json['status'] as String);
    final duration = json['durationMs'] as int;
    final remaining = json['remainingMs'] as int;
    final deadline = json['deadline'] == null
        ? null
        : DateTime.parse(json['deadline'] as String);
    if (owner.trim().isEmpty ||
        duration < 60000 ||
        duration > (phase == FocusPhase.focus ? 180 : 60) * 60000 ||
        remaining < 0 ||
        remaining > duration ||
        (status == TimerStatus.finished ? remaining != 0 : remaining == 0) ||
        (status == TimerStatus.running
            ? deadline == null || !deadline.isUtc
            : deadline != null)) {
      throw const FormatException('Invalid saved focus timer.');
    }
    if (json['taskSession'] != null && json['session'] != null) {
      throw const FormatException('Ambiguous focus receipt.');
    }
    final raw =
        (json['taskSession'] ?? json['session']) as Map<String, dynamic>?;
    final receipt = raw?['id'] as String?;
    final study = raw?['study'] as Map<String, dynamic>?;
    if (study != null && (mode != TaskMode.campus || duration % 60000 != 0)) {
      throw const FormatException('Invalid saved study session.');
    }
    if (raw != null) validateDocumentId(receipt ?? '');
    final link = json['taskSession'] == null
        ? null
        : FocusTaskLink(
            sessionId: raw!['id'] as String,
            taskId: raw['taskId'] as String,
            title: raw['title'] as String,
          );
    final started = raw == null
        ? null
        : DateTime.parse(raw['startedAt'] as String);
    final ended = raw?['endedAt'] == null
        ? null
        : DateTime.parse(raw!['endedAt'] as String);
    final focused = raw?['focusedMs'] as int?;
    final recorded = raw?['recorded'] as bool? ?? false;
    if (raw != null &&
        ((link != null && mode != TaskMode.personal) ||
            phase != FocusPhase.focus ||
            started == null ||
            !started.isUtc ||
            started.year < 1 ||
            started.year > 9999 ||
            (status == TimerStatus.finished
                ? ended == null ||
                      !ended.isUtc ||
                      ended.isBefore(started) ||
                      ended.year > 9999 ||
                      focused == null ||
                      focused < 0 ||
                      focused > duration ||
                      focused > ended.difference(started).inMilliseconds
                : ended != null || focused != null || recorded))) {
      throw const FormatException('Invalid linked focus session.');
    }
    return FocusTimer._(
      owner: owner,
      mode: mode,
      phase: phase,
      status: status,
      durationMilliseconds: duration,
      remainingMilliseconds: remaining,
      deadline: deadline,
      taskLink: link,
      studyLink: study == null
          ? null
          : FocusStudyLink(
              id: study['id'] as String,
              courseId: study['courseId'] as String,
              courseLabel: study['courseLabel'] as String,
              minutes: duration ~/ 60000,
            ),
      sessionId: receipt,
      startedAt: started,
      endedAt: ended,
      focusedMilliseconds: focused,
      recorded: recorded,
    );
  }
}

abstract interface class FocusTimerRepository {
  Future<FocusTimer?> read(String owner);
  Future<void> save(FocusTimer timer);
  Future<void> clear(String owner);
}

/// The calendar plan is stable across runs. Each run has its own receipt ID.
class FocusStudyLink {
  FocusStudyLink({
    required this.id,
    required this.courseId,
    required this.courseLabel,
    required this.minutes,
  }) {
    validateDocumentId(id);
    validateDocumentId(courseId);
    if (courseLabel.trim().isEmpty || minutes < 1 || minutes > 180) {
      throw const FormatException('Invalid study session.');
    }
  }
  final String id, courseId, courseLabel;
  final int minutes;
}

class FocusTaskLink {
  FocusTaskLink({
    required this.sessionId,
    required this.taskId,
    required this.title,
  }) {
    validateDocumentId(sessionId);
    validateDocumentId(taskId);
    if (title.trim().isEmpty || title.length > 160) {
      throw const FormatException('Invalid task title.');
    }
  }
  final String sessionId, taskId, title;
}
