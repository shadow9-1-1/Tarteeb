import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/domain/field_validation.dart';
import '../../../core/widgets/app_confirmation_sheet.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/tasks/application/task_actions.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/time_block_providers.dart';
import '../domain/personal_planner.dart';
import 'personal_schedule_warning.dart';

class PlannerScheduleDialog extends ConsumerStatefulWidget {
  const PlannerScheduleDialog({
    required Task this.task,
    required this.date,
    required this.zone,
    super.key,
  }) : draft = null,
       onCreated = null;
  const PlannerScheduleDialog.timeBlock({
    required TimeBlockDraft this.draft,
    required ValueChanged<DateTime> this.onCreated,
    required this.date,
    required this.zone,
    super.key,
  }) : task = null;
  final Task? task;
  final TimeBlockDraft? draft;
  final ValueChanged<DateTime>? onCreated;
  final DateTime date;
  final String zone;
  @override
  ConsumerState<PlannerScheduleDialog> createState() => _ScheduleState();
}

class _ScheduleState extends ConsumerState<PlannerScheduleDialog> {
  final _form = GlobalKey<FormState>();
  late final TaskActions? _actions;
  final _title = TextEditingController();
  final _titleKey = GlobalKey<FormFieldState<String>>();
  bool get _isBlock => widget.draft != null;
  bool get _current => _isBlock
      ? identical(
          widget.draft!.repository,
          ref.read(timeBlockRepositoryProvider),
        )
      : identical(_actions, ref.read(taskActionsProvider));
  late final Map<IntervalField, TextEditingController> _controllers;
  late final Map<IntervalField, String> _initial;
  final _keys = {for (final f in IntervalField.values) f: GlobalKey()};
  Map<IntervalField, String> _errors = {};
  bool _saving = false, _allowExit = false;
  bool _checking = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _actions = _isBlock ? null : ref.read(taskActionsProvider);
    final day = widget.date.toIso8601String().substring(0, 10);
    _initial = widget.task?.startsAt == null
        ? {
            IntervalField.startDate: day,
            IntervalField.startTime: '09:00',
            IntervalField.endDate: day,
            IntervalField.endTime: '10:00',
          }
        : PersonalPlanner.inputFor(
            widget.task?.startsAt,
            widget.task?.endsAt,
            widget.zone,
          );
    _controllers = {
      for (final e in _initial.entries)
        e.key: TextEditingController(text: e.value),
    };
  }

  @override
  void dispose() {
    _title.dispose();
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dirty =>
      _title.text.isNotEmpty ||
      _controllers.entries.any((e) => e.value.text != _initial[e.key]);

  Future<void> _cancel() async {
    if (_saving) return;
    if (_dirty) {
      final discard = await showAppConfirmationSheet(
        context: context,
        title: _isBlock
            ? context.tr("Discard time block?")
            : context.tr("Discard schedule changes?"),
        message: context.tr("Your changes have not been saved."),
        confirmLabel: context.tr("Discard changes"),
        cancelLabel: context.tr("Keep editing"),
        destructive: true,
      );
      if (!discard || !mounted) return;
    }
    setState(() => _allowExit = true);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save({bool remove = false}) async {
    if (_saving) return;
    if (!_current) {
      setState(
        () => _error = context.tr(
          "Your account changed. Close this form and reopen the planner.",
        ),
      );
      return;
    }
    DateTime? start, end;
    if (remove) {
      final confirmed = await showAppConfirmationSheet(
        context: context,
        title: context.tr("Remove time block?"),
        message: context.tr(
          "Keep the task, deadline and checklist without a scheduled time.",
        ),
        confirmLabel: context.tr("Remove time block"),
      );
      if (!confirmed || !mounted) return;
    } else {
      // A saved DST fold can have an end wall-clock time before its start.
      // Unchanged forms validate the actual instants, not a reinterpreted clock.
      final value = !_dirty && widget.task?.startsAt != null
          ? IntervalValidation(
              {
                IntervalField.endTime: ?validateTimeInterval(
                  widget.task?.startsAt,
                  widget.task?.endsAt,
                ),
              },
              start: widget.task?.startsAt,
              end: widget.task?.endsAt,
            )
          : PersonalPlanner.validate({
              for (final e in _controllers.entries) e.key: e.value.text,
            }, widget.zone);
      setState(() => _errors = value.errors);
      if (!_form.currentState!.validate()) {
        final target = _titleKey.currentState?.hasError == true
            ? _titleKey.currentContext
            : _keys[value.errors.keys.first]!.currentContext;
        if (target != null) {
          await Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 200),
          );
        }
        return;
      }
      start = value.start;
      end = value.end;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _checking =
          !remove &&
          widget.task?.isCompleted != true &&
          (_isBlock || _dirty || widget.task?.startsAt == null);
      _error = null;
    });
    try {
      if (_checking) {
        final confirmed = await confirmPersonalSchedule(
          context,
          ref,
          CalendarEntry(
            id: widget.task?.id ?? widget.draft?.documentId ?? '',
            kind: _isBlock
                ? CalendarEntryKind.calendar
                : CalendarEntryKind.task,
            title: widget.task?.title ?? _title.text.trim(),
            at: start!,
            until: end!,
          ),
          widget.zone,
        );
        if (!mounted || !confirmed || !_current) return;
        setState(() => _checking = false);
      }
      if (widget.draft case final draft?) {
        await draft.create(
          title: _title.text,
          start: start!,
          end: end!,
          zone: widget.zone,
        );
        if (!mounted || !_current) return;
        widget.onCreated!(CalendarCalculator.local(start, widget.zone));
        const mode = TaskMode.personal;
        ref.read(planningRevisionProvider(mode).notifier).changed();
        ref.invalidate(calendarEvents.list(mode));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr("Time block saved."))),
        );
        Navigator.of(context).pop();
      } else {
        await _actions!.schedule(widget.task!, start, end);
        if (!mounted || !_current) return;
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted && _current) {
        setState(
          () => _error = repositoryWriteMessage(
            error,
            _isBlock
                ? context.tr("Time block could not be saved. Please try again.")
                : context.tr("Plan could not be saved. Please try again."),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _checking = false;
          _saving = false;
        });
      }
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
                  _isBlock
                      ? context.tr("New time block")
                      : context.tr("Schedule {0}", [widget.task!.title]),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  context.tr(
                    "Time zone: {0}. Use YYYY-MM-DD and 24-hour HH:mm. Overnight blocks are allowed.",
                    [widget.zone],
                  ),
                ),
                if (_isBlock)
                  TextFormField(
                    key: _titleKey,
                    controller: _title,
                    enabled: !_saving,
                    decoration: InputDecoration(
                      labelText: context.tr("Title"),
                      errorMaxLines: 4,
                    ),
                    validator: (v) =>
                        context.validation(TimeBlockDraft.validateTitle(v)),
                    onChanged: (_) => setState(() {}),
                  ),
                for (final f in IntervalField.values)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextFormField(
                      key: _keys[f],
                      controller: _controllers[f],
                      enabled: !_saving,
                      decoration: InputDecoration(
                        errorMaxLines: 8,
                        labelText: switch (f) {
                          IntervalField.startDate => context.tr("Start date"),
                          IntervalField.startTime => context.tr("Start time"),
                          IntervalField.endDate => context.tr("End date"),
                          IntervalField.endTime => context.tr("End time"),
                        },
                      ),
                      validator: (_) => context.validation(_errors[f]),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                const SizedBox(height: 16),
                if (_error != null) AppErrorBanner(message: _error!),
                if (_checking)
                  Text(context.tr("Checking schedule…"))
                else if (_saving)
                  Text(
                    _isBlock
                        ? context.tr("Saving time block…")
                        : context.tr("Saving plan…"),
                  ),
                FilledButton(
                  onPressed: _saving ? null : () => _save(),
                  child: Text(
                    _isBlock
                        ? context.tr("Save time block")
                        : context.tr("Save plan"),
                  ),
                ),
                if (widget.task?.startsAt != null)
                  TextButton(
                    onPressed: _saving ? null : () => _save(remove: true),
                    child: Text(context.tr("Remove time block")),
                  ),
                TextButton(
                  onPressed: _saving ? null : _cancel,
                  child: Text(context.tr("Cancel")),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class AddTimeBlockButton extends ConsumerWidget {
  const AddTimeBlockButton({
    required this.date,
    required this.zone,
    required this.onCreated,
    super.key,
  });

  final DateTime date;
  final String zone;
  final ValueChanged<DateTime> onCreated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(timeBlockRepositoryProvider);
    if (repository == null) return const SizedBox.shrink();
    return FilledButton.icon(
      icon: const Icon(Icons.add),
      label: Text(context.tr("Add time block")),
      onPressed: () async {
        final draft = TimeBlockDraft(repository);
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => PlannerScheduleDialog.timeBlock(
            draft: draft,
            date: date,
            zone: zone,
            onCreated: onCreated,
          ),
        );
      },
    );
  }
}
