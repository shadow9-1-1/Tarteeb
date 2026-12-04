import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/field_validation.dart';
import '../../../core/widgets/app_confirmation_sheet.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/tasks/application/task_actions.dart';
import '../../shared/tasks/domain/task.dart';
import '../domain/personal_planner.dart';

class PlannerScheduleDialog extends ConsumerStatefulWidget {
  const PlannerScheduleDialog({
    required this.task,
    required this.date,
    required this.zone,
    super.key,
  });
  final Task task;
  final DateTime date;
  final String zone;
  @override
  ConsumerState<PlannerScheduleDialog> createState() => _ScheduleState();
}

class _ScheduleState extends ConsumerState<PlannerScheduleDialog> {
  final _form = GlobalKey<FormState>();
  late final TaskActions _actions;
  late final Map<IntervalField, TextEditingController> _controllers;
  late final Map<IntervalField, String> _initial;
  final _keys = {for (final f in IntervalField.values) f: GlobalKey()};
  Map<IntervalField, String> _errors = {};
  bool _saving = false, _allowExit = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _actions = ref.read(taskActionsProvider);
    final day = widget.date.toIso8601String().substring(0, 10);
    _initial = widget.task.startsAt == null
        ? {
            IntervalField.startDate: day,
            IntervalField.startTime: '09:00',
            IntervalField.endDate: day,
            IntervalField.endTime: '10:00',
          }
        : PersonalPlanner.inputFor(
            widget.task.startsAt,
            widget.task.endsAt,
            widget.zone,
          );
    _controllers = {
      for (final e in _initial.entries)
        e.key: TextEditingController(text: e.value),
    };
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dirty =>
      _controllers.entries.any((e) => e.value.text != _initial[e.key]);

  Future<void> _cancel() async {
    if (_saving) return;
    if (_dirty) {
      final discard = await showAppConfirmationSheet(
        context: context,
        title: 'Discard schedule changes?',
        message: 'Your changes have not been saved.',
        confirmLabel: 'Discard changes',
        cancelLabel: 'Keep editing',
        destructive: true,
      );
      if (!discard || !mounted) return;
    }
    setState(() => _allowExit = true);
    if (mounted) Navigator.of(context).pop(false);
  }

  Future<void> _save({bool remove = false}) async {
    if (_saving) return;
    if (!identical(_actions, ref.read(taskActionsProvider))) {
      setState(
        () => _error =
            'Your account changed. Close this form and reopen the planner.',
      );
      return;
    }
    DateTime? start, end;
    if (remove) {
      final confirmed = await showAppConfirmationSheet(
        context: context,
        title: 'Remove time block?',
        message:
            'Keep the task, deadline and checklist without a scheduled time.',
        confirmLabel: 'Remove time block',
      );
      if (!confirmed || !mounted) return;
    } else {
      // A saved DST fold can have an end wall-clock time before its start.
      // Unchanged forms validate the actual instants, not a reinterpreted clock.
      final value = !_dirty && widget.task.startsAt != null
          ? IntervalValidation(
              {
                IntervalField.endTime: ?validateTimeInterval(
                  widget.task.startsAt,
                  widget.task.endsAt,
                ),
              },
              start: widget.task.startsAt,
              end: widget.task.endsAt,
            )
          : PersonalPlanner.validate({
              for (final e in _controllers.entries) e.key: e.value.text,
            }, widget.zone);
      setState(() => _errors = value.errors);
      _form.currentState!.validate();
      if (!value.isValid) {
        final target = _keys[value.errors.keys.first]!.currentContext;
        if (target != null) {
          await Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 200),
          );
        }
        return;
      }
      // Keep exact instants on an unchanged save, including seconds/DST folds.
      start = !_dirty && widget.task.startsAt != null
          ? widget.task.startsAt
          : value.start;
      end = !_dirty && widget.task.endsAt != null
          ? widget.task.endsAt
          : value.end;
    }
    final actions = _actions;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await actions.schedule(widget.task, start, end);
      if (!mounted || !identical(actions, ref.read(taskActionsProvider))) {
        return;
      }
      setState(() => _allowExit = true);
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted && identical(actions, ref.read(taskActionsProvider))) {
        setState(
          () => _error = repositoryWriteMessage(
            error,
            'Plan could not be saved. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _allowExit || (!_saving && !_dirty),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_saving) _cancel();
    },
    child: Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Schedule ${widget.task.title}',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  'Time zone: ${widget.zone}. Use YYYY-MM-DD and 24-hour HH:mm. Overnight blocks are allowed.',
                ),
                for (final f in IntervalField.values)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextFormField(
                      key: _keys[f],
                      controller: _controllers[f],
                      enabled: !_saving,
                      decoration: InputDecoration(
                        labelText: switch (f) {
                          IntervalField.startDate => 'Start date',
                          IntervalField.startTime => 'Start time',
                          IntervalField.endDate => 'End date',
                          IntervalField.endTime => 'End time',
                        },
                      ),
                      validator: (_) => _errors[f],
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                const SizedBox(height: 16),
                if (_error != null) AppErrorBanner(message: _error!),
                if (_saving) const Text('Saving plan…'),
                FilledButton(
                  onPressed: _saving ? null : () => _save(),
                  child: const Text('Save plan'),
                ),
                if (widget.task.startsAt != null)
                  TextButton(
                    onPressed: _saving ? null : () => _save(remove: true),
                    child: const Text('Remove time block'),
                  ),
                TextButton(
                  onPressed: _saving ? null : _cancel,
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
