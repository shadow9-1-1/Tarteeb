import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../calendar/domain/calendar_repository.dart';
import '../../planning/domain/planning_records.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/reminder.dart';

final reminderControllerProvider = Provider<ReminderController?>((ref) => null);
final reminderStateProvider = StreamProvider<ReminderState>((ref) {
  final controller = ref.watch(reminderControllerProvider);
  if (controller == null) return Stream.value(const ReminderState());
  return Stream<ReminderState>.multi((sink) {
    final subscription = controller.changes.listen(sink.add);
    sink.add(controller.state);
    sink.onCancel = subscription.cancel;
  });
});

class ReminderState {
  const ReminderState({
    this.owner,
    this.busy = false,
    this.message,
    this.inputError = false,
    this.reminders = const {},
    this.delivery = const {},
  });
  final String? owner, message;
  final bool busy;
  final bool inputError;
  final Map<String, Reminder> reminders;
  final Map<String, ReminderDelivery> delivery;
}

/// Serial intent journal + device reconciliation. Task writes never depend on
/// permission or delivery. Generation guards prevent cross-account late writes.
class ReminderController {
  ReminderController(this.repository, this.device, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;
  final ReminderRepository repository;
  final DeviceNotifications device;
  final DateTime Function() clock;
  final _changes = StreamController<ReminderState>.broadcast(sync: true);
  Stream<ReminderState> get changes => _changes.stream;
  ReminderState state = const ReminderState();
  Future<void> _queue = Future.value();
  String? _owner;
  bool _enabled = false, _disposed = false, _configured = false;
  bool _clearRequired = false;
  String _zone = 'UTC';
  CalendarRepository? _sources;
  int _generation = 0;
  void _emit(ReminderState next) {
    if (!_disposed) {
      state = next;
      _changes.add(next);
    }
  }

  bool _current(int token) => !_disposed && token == _generation;

  Future<bool> configure({
    required String? owner,
    required bool enabled,
    required String timeZone,
    required CalendarRepository? sources,
  }) {
    final changed = !_configured || owner != _owner;
    _configured = true;
    if (!changed &&
        enabled == _enabled &&
        timeZone == _zone &&
        identical(sources, _sources)) {
      return Future.value(true);
    }
    _owner = owner;
    _enabled = enabled;
    _zone = timeZone;
    _sources = sources;
    _clearRequired = true;
    final token = ++_generation;
    return _run(token, () async {
      if (_current(token)) await _sync(token);
    });
  }

  Future<bool> _run(int token, Future<void> Function() action) {
    final operation = _queue.then((_) async {
      if (!_current(token)) return false;
      _emit(
        ReminderState(
          owner: _owner,
          busy: true,
          reminders: state.owner == _owner ? state.reminders : const {},
          delivery: state.owner == _owner ? state.delivery : const {},
        ),
      );
      try {
        await action();
        return _current(token);
      } catch (error) {
        if (error is! ReminderInputFailure &&
            _current(token) &&
            _owner != null) {
          try {
            final saved = await repository.read(_owner!);
            if (_current(token)) {
              _emit(
                ReminderState(
                  owner: _owner,
                  reminders: {
                    for (final r in saved.where((r) => !r.removed))
                      r.source.key: r,
                  },
                  delivery: {
                    for (final r in saved)
                      r.source.key: ReminderDelivery.failed,
                  },
                ),
              );
            }
          } catch (_) {
            /* Keep the last known state and expose retry below. */
          }
        }
        if (_current(token)) {
          _emit(
            ReminderState(
              owner: _owner,
              reminders: state.reminders,
              delivery: state.delivery,
              message: error is ReminderInputFailure ? error.message : 'Device reminders could not be updated. Retry to reconcile pending alarms.',
              inputError: error is ReminderInputFailure,
            ),
          );
        }
        return false;
      } finally {
        if (_current(token) && state.busy) {
          _emit(
            ReminderState(
              owner: _owner,
              reminders: state.reminders,
              delivery: state.delivery,
              message: state.message,
            ),
          );
        }
      }
    });
    _queue = operation.then((_) {});
    return operation;
  }

  Future<bool> refresh() => _run(_generation, () => _sync(_generation));

  /// Retirement runs on the same queue as alarm reconciliation. A later
  /// session must neither cancel this cleanup nor lose its own reminder IDs.
  Future<void> forgetOwner(String owner) {
    final operation = _queue.then((_) async {
      for (final reminder in await repository.read(owner)) {
        await device.cancel(reminder.alarmId);
        await repository.delete(owner, reminder.source.key);
      }
    });
    _queue = operation.catchError((Object _) {});
    return operation;
  }

  Future<bool> save(
    ReminderSource source, {
    required int leadMinutes,
    required int minuteOfDay,
  }) {
    final token = _generation, owner = _owner;
    return _run(token, () async {
      if (owner == null || _sources == null) {
        throw const ReminderInputFailure(
          'Sign in before scheduling a reminder.',
        );
      }
      if (!device.supported) {
        throw const ReminderInputFailure(
          'Local reminders are available on Android and iOS.',
        );
      }
      if (!_enabled) {
        throw const ReminderInputFailure(
          'Enable Notifications in Preferences, then save this reminder.',
        );
      }
      final records = await _sources!.read(source.mode);
      if (!_current(token)) return;
      if (records.ownerId != owner) {
        throw const ReminderInputFailure(
          'Your session changed. Reopen the task or event.',
        );
      }
      final target = ReminderTargets.resolve(source, records);
      if (target == null) {
        throw const ReminderInputFailure(
          'This task or event is no longer eligible for a reminder.',
        );
      }
      final existing = await repository.read(owner);
      if (!_current(token)) return;
      Reminder? old;
      for (final item in existing) {
        if (item.source.key == source.key) old = item;
      }
      if (old == null && existing.length >= 60) {
        throw const ReminderInputFailure(
          'This device supports up to 60 saved reminders. Remove one before adding another.',
        );
      }
      final reminder = Reminder(
        owner: owner,
        source: source,
        alarmId: old?.alarmId ?? await repository.allocateId(),
        leadMinutes: leadMinutes,
        minuteOfDay: minuteOfDay,
      );
      DateTime at;
      try {
        at = target.fireAt(reminder, _zone);
      } on FormatException {
        throw const ReminderInputFailure(
          'This local time does not exist. Choose another reminder time.',
        );
      }
      if (!at.isAfter(clock())) {
        throw const ReminderInputFailure(
          'Choose a reminder time in the future.',
        );
      }
      if (!_current(token)) return;
      // Persist intent before touching the OS; interrupted edits are recoverable.
      await repository.save(reminder);
      await device.cancel(reminder.alarmId);
      if (!_current(token)) return;
      await device.permission(
        request: true,
      ); // only a deliberate Save can prompt
      if (_current(token)) await _sync(token);
    });
  }

  Future<bool> remove(String key) {
    final token = _generation, owner = _owner;
    return _run(token, () async {
      if (owner == null) return;
      for (final reminder in await repository.read(owner)) {
        if (!_current(token)) return;
        if (reminder.source.key == key) {
          await repository.save(reminder.removing());
          await device.cancel(reminder.alarmId);
          await repository.delete(owner, key);
        }
      }
      if (_current(token)) await _sync(token);
    });
  }

  /// Cancel first after an acknowledged source mutation, even if reload fails.
  Future<bool> sourceChanged(TaskMode mode) {
    final token = _generation, owner = _owner;
    return _run(token, () async {
      if (owner == null) return;
      for (final reminder in await repository.read(owner)) {
        if (!_current(token)) return;
        if (reminder.source.mode == mode) await device.cancel(reminder.alarmId);
      }
      if (_current(token)) await _sync(token);
    });
  }

  Future<void> _sync(int token) async {
    if (_clearRequired) {
      await device.cancelAll();
      if (!_current(token)) return;
      _clearRequired = false;
    }
    final owner = _owner;
    if (owner == null) {
      _emit(const ReminderState());
      return;
    }
    final reminders = await repository.read(owner);
    if (!_current(token)) return;
    final pending = await device.pending();
    if (!_current(token)) return;
    final ownedIds = reminders.map((r) => r.alarmId).toSet();
    for (final id in pending.keys.where((id) => !ownedIds.contains(id))) {
      await device.cancel(id);
      if (!_current(token)) return;
    }
    final allowed = _enabled && device.supported && await device.permission();
    if (!allowed) await device.cancelAll();
    final loaded = <TaskMode, PlanningRecords>{};
    final visible = <String, Reminder>{},
        delivery = <String, ReminderDelivery>{};
    for (final reminder in reminders) {
      if (!_current(token)) return;
      final key = reminder.source.key;
      if (reminder.removed) {
        await device.cancel(reminder.alarmId);
        await repository.delete(owner, key);
        continue;
      }
      visible[key] = reminder;
      if (!allowed && _sources == null) {
        delivery[key] = !device.supported
            ? ReminderDelivery.unsupported
            : !_enabled
            ? ReminderDelivery.disabled
            : ReminderDelivery.denied;
        continue;
      }
      final mode = reminder.source.mode;
      final records = loaded[mode] ??= await _sources!.read(mode);
      if (!_current(token)) return;
      if (records.ownerId != owner) throw StateError('Owner changed.');
      final target = ReminderTargets.resolve(reminder.source, records);
      if (target == null) {
        await repository.save(reminder.removing());
        await device.cancel(reminder.alarmId);
        await repository.delete(owner, key);
        visible.remove(key);
        continue;
      }
      if (!allowed) {
        delivery[key] = !device.supported
            ? ReminderDelivery.unsupported
            : !_enabled
            ? ReminderDelivery.disabled
            : ReminderDelivery.denied;
        continue;
      }
      DateTime at;
      try {
        at = target.fireAt(reminder, _zone);
      } on FormatException {
        await device.cancel(reminder.alarmId);
        delivery[key] = ReminderDelivery.failed;
        continue;
      }
      if (!at.isAfter(clock())) {
        await device.cancel(reminder.alarmId);
        delivery[key] = ReminderDelivery.expired;
        continue;
      }
      final fingerprint = '${reminder.owner}|$key|${at.microsecondsSinceEpoch}';
      if (pending[reminder.alarmId] != fingerprint) {
        await device.cancel(reminder.alarmId);
        if (!_current(token)) return;
        await device.schedule(reminder.alarmId, at, fingerprint);
        if (!_current(token)) {
          await device.cancel(reminder.alarmId);
          return;
        }
      }
      delivery[key] = ReminderDelivery.scheduled;
    }
    if (_current(token)) {
      _emit(
        ReminderState(
          owner: owner,
          reminders: Map.unmodifiable(visible),
          delivery: Map.unmodifiable(delivery),
        ),
      );
    }
  }

  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_changes.close());
  }
}

class ReminderInputFailure implements Exception {
  const ReminderInputFailure(this.message);
  final String message;
}
