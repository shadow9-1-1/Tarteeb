import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/app_error_banner.dart';
import '../application/reminder_controller.dart';
import '../domain/reminder.dart';

class ReminderControl extends ConsumerStatefulWidget {
  const ReminderControl({
    required this.source,
    this.dateOnly = false,
    this.initialLeadMinutes = 15,
    super.key,
  });
  final ReminderSource source;
  final bool dateOnly;
  final int initialLeadMinutes;
  @override
  ConsumerState<ReminderControl> createState() => _ReminderControlState();
}

class _ReminderControlState extends ConsumerState<ReminderControl> {
  late int _lead;
  int _minute = 540;
  @override
  void initState() {
    super.initState();
    _lead = widget.initialLeadMinutes;
  }

  bool _dirty = false, _saving = false;
  String? _error;
  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(reminderControllerProvider);
    if (controller == null) return const SizedBox.shrink();
    final state =
        ref.watch(reminderStateProvider).asData?.value ?? controller.state;
    final saved = state.reminders[widget.source.key];
    if (!_dirty && saved != null) {
      _lead = saved.leadMinutes;
      _minute = saved.minuteOfDay;
    }
    final busy = _saving || state.busy;
    final status = switch (state.delivery[widget.source.key]) {
      ReminderDelivery.scheduled => 'Scheduled on this device',
      ReminderDelivery.denied => 'Permission denied. Your task or event is still saved. Enable notifications in device settings, then retry.',
      ReminderDelivery.disabled =>
        'Paused. Enable Notifications in Preferences to schedule.',
      ReminderDelivery.expired =>
        'Reminder time has passed. Edit or remove this reminder.',
      ReminderDelivery.unsupported =>
        'Local reminders are available on Android and iOS.',
      ReminderDelivery.failed =>
        'Reminder needs attention. Retry or remove it.',
      null => 'No reminder scheduled',
    };
    Future<void> action(Future<bool> Function() run) async {
      if (busy) return;
      setState(() => _saving = true);
      final result = await run();
      if (mounted) {
        setState(() {
          _saving = false;
          _error = result ? null : controller.state.message;
          if (result) _dirty = false;
        });
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Reminder',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          Semantics(liveRegion: true, child: Text(status)),
          if (!controller.device.supported)
            const Text(
              'Use the Android or iOS app to schedule device reminders.',
            )
          else ...[
            DropdownButtonFormField<int>(
              initialValue: _lead,
              isExpanded: true,
              itemHeight: null,
              decoration: const InputDecoration(labelText: 'Remind me'),
              items: [
                for (final (value, label) in [
                  (0, 'At the event time'),
                  (5, '5 minutes before'),
                  (15, '15 minutes before'),
                  (60, '1 hour before'),
                  (1440, '1 day before'),
                ])
                  DropdownMenuItem(value: value, child: Text(label)),
              ],
              onChanged: busy
                  ? null
                  : (value) => setState(() {
                      _lead = value!;
                      _dirty = true;
                    }),
            ),
            if (widget.dateOnly)
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        final time = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(
                            hour: _minute ~/ 60,
                            minute: _minute % 60,
                          ),
                          helpText: 'Time on the due date',
                        );
                        if (time != null && mounted) {
                          setState(() {
                            _minute = time.hour * 60 + time.minute;
                            _dirty = true;
                          });
                        }
                      },
                child: Text(
                  'Due-date time: ${TimeOfDay(hour: _minute ~/ 60, minute: _minute % 60).format(context)} (account time zone)',
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => action(
                          () => controller.save(
                            widget.source,
                            leadMinutes: _lead,
                            minuteOfDay: _minute,
                          ),
                        ),
                  child: Text(
                    _saving
                        ? 'Updating reminder'
                        : saved == null
                        ? 'Save reminder'
                        : 'Update reminder',
                  ),
                ),
                if (saved != null)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => action(
                            () => controller.remove(widget.source.key),
                          ),
                    child: const Text('Remove reminder'),
                  ),
              ],
            ),
          ],
          if (_error != null && _error == state.message)
            AppErrorBanner(
              message: _error!,
              actionLabel: state.inputError ? null : 'Retry reminders',
              onAction: busy || state.inputError ? null : controller.refresh,
            ),
        ],
      ),
    );
  }
}
