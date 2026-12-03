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
  });

  factory FocusTimer.start({
    required String owner,
    required TaskMode mode,
    required FocusPhase phase,
    required FocusSettings settings,
    required DateTime now,
  }) {
    if (owner.trim().isEmpty) throw ArgumentError('An owner is required.');
    final duration = Duration(minutes: phase.minutes(settings));
    return FocusTimer._(
      owner: owner,
      mode: mode,
      phase: phase,
      status: TimerStatus.running,
      durationMilliseconds: duration.inMilliseconds,
      remainingMilliseconds: duration.inMilliseconds,
      deadline: now.toUtc().add(duration),
    );
  }

  final String owner;
  final TaskMode mode;
  final FocusPhase phase;
  final TimerStatus status;
  final int durationMilliseconds, remainingMilliseconds;
  final DateTime? deadline;

  Duration remainingAt(DateTime now) => Duration(
    milliseconds: status == TimerStatus.running
        ? deadline!
              .difference(now.toUtc())
              .inMilliseconds
              .clamp(0, remainingMilliseconds)
        : remainingMilliseconds,
  );

  FocusTimer at(DateTime now) =>
      status == TimerStatus.running && remainingAt(now) == Duration.zero
      ? finish()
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

  FocusTimer finish() => _copy(status: TimerStatus.finished, remaining: 0);

  FocusTimer _copy({
    required TimerStatus status,
    required int remaining,
    DateTime? deadline,
  }) => FocusTimer._(
    owner: owner,
    mode: mode,
    phase: phase,
    status: status,
    durationMilliseconds: durationMilliseconds,
    remainingMilliseconds: remaining,
    deadline: deadline,
  );

  Map<String, Object?> toJson() => {
    'owner': owner,
    'mode': mode.name,
    'phase': phase.name,
    'status': status.name,
    'durationMs': durationMilliseconds,
    'remainingMs': remainingMilliseconds,
    'deadline': deadline?.toIso8601String(),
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
    return FocusTimer._(
      owner: owner,
      mode: mode,
      phase: phase,
      status: status,
      durationMilliseconds: duration,
      remainingMilliseconds: remaining,
      deadline: deadline,
    );
  }
}

abstract interface class FocusTimerRepository {
  Future<FocusTimer?> read(String owner);
  Future<void> save(FocusTimer timer);
  Future<void> clear(String owner);
}
