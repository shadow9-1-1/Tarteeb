import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/domain/repository_failure.dart';
import '../../../core/widgets/app_confirmation_sheet.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/habit_providers.dart';
import '../domain/habit_schedule.dart';

class HabitEditorDialog extends ConsumerStatefulWidget {
  const HabitEditorDialog({
    this.habit,
    required this.zone,
    required this.now,
    super.key,
  });
  final HabitDocument? habit;
  final String zone;
  final DateTime now;
  @override
  ConsumerState<HabitEditorDialog> createState() => _HabitEditorState();
}

class _HabitEditorState extends ConsumerState<HabitEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  final _keys = {for (final f in HabitField.values) f: GlobalKey()};
  late final HabitActions _actions;
  late final Map<HabitField, String> _initial;
  late final Map<HabitField, TextEditingController> _inputs;
  late Set<int> _days;
  late String _frequency;
  DocumentMetadata? _metadata;
  HabitDocument? _submitted;
  bool _busy = false, _allowExit = false, _uncertain = false;
  String? _error;
  Map<HabitField, String> _errors = {};
  @override
  void initState() {
    super.initState();
    _actions = ref.read(habitActionsProvider);
    final habit = widget.habit;
    _metadata = habit?.metadata;
    _days = (habit?.weekdays ?? [1, 2, 3, 4, 5, 6, 7]).toSet();
    _frequency = _days.length == 7
        ? 'Daily'
        : _days.length == 1
        ? 'Weekly'
        : 'Selected weekdays';
    _initial = {
      HabitField.title: habit?.title ?? '',
      HabitField.notes: habit?.notes ?? '',
      HabitField.startDate:
          habit?.startDate ??
          CalendarCalculator.local(
            widget.now,
            widget.zone,
          ).toIso8601String().substring(0, 10),
      HabitField.reminder: HabitSchedule.time(habit?.reminderMinute),
      HabitField.timeZone: habit?.timeZone ?? widget.zone,
    };
    _inputs = {
      for (final e in _initial.entries)
        e.key: TextEditingController(text: e.value),
    };
  }

  @override
  void dispose() {
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  HabitForm get _form => HabitForm(
    title: _inputs[HabitField.title]!.text,
    notes: _inputs[HabitField.notes]!.text,
    startDate: _inputs[HabitField.startDate]!.text,
    timeZone: _inputs[HabitField.timeZone]!.text,
    reminder: _inputs[HabitField.reminder]!.text,
    weekdays: _days,
  );
  bool get _dirty =>
      _inputs.entries.any((e) => e.value.text != _initial[e.key]) ||
      _days.length != (widget.habit?.weekdays.length ?? 7) ||
      !_days.containsAll(widget.habit?.weekdays ?? [1, 2, 3, 4, 5, 6, 7]);
  bool get _current {
    try {
      return identical(_actions, ref.read(habitActionsProvider));
    } catch (_) {
      return false;
    }
  }

  void _close() {
    setState(() => _allowExit = true);
    Navigator.of(context).pop();
  }

  Future<void> _cancel() async {
    if (_busy) return;
    if (_dirty && _current) {
      final discard = await showAppConfirmationSheet(
        context: context,
        title: context.tr("Discard habit changes?"),
        message: context.tr("Your draft will be discarded."),
        confirmLabel: context.tr("Discard changes"),
        cancelLabel: context.tr("Keep editing"),
        destructive: true,
      );
      if (!discard || !mounted) return;
    }
    _close();
  }

  Future<void> _save({bool archive = false}) async {
    if (_busy || _uncertain || !_current) return;
    if (archive) {
      final confirmed = await showAppConfirmationSheet(
        context: context,
        title: context.tr("Archive habit?"),
        message: context.tr(
          "Hide this habit from future schedules and cancel its saved device reminders.",
        ),
        confirmLabel: context.tr("Archive habit"),
        destructive: true,
      );
      if (!confirmed || !mounted || !_current) return;
    } else {
      setState(() => _errors = _form.errors);
      _formKey.currentState!.validate();
      if (_errors.isNotEmpty) {
        final target = _keys[_errors.keys.first]!.currentContext;
        if (target != null) {
          await Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 200),
          );
        }
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _metadata ??= _actions.repository.newMetadata();
      _submitted = archive
          ? PlanningDocument.fromFields(_metadata!, DocumentKind.habit, {
              ...widget.habit!.fields,
              'archived': true,
            }) as HabitDocument
          : _form.document(_metadata!);
      await _actions.save(_submitted!, create: widget.habit == null);
      if (mounted && _current) _close();
    } catch (error) {
      if (mounted && _current) {
        setState(() {
          _error = repositoryWriteMessage(
            error,
            context.tr("Habit could not be saved. Please try again."),
          );
          _uncertain =
              error is RepositoryFailure && error.writeMayHaveCommitted;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkSaved() async {
    if (_busy || !_current) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await _actions.repository.fetch(
        _metadata!.id,
        TaskMode.personal,
      );
      if (!mounted || !_current) return;
      if (saved != null && HabitSchedule.same(saved, _submitted!)) {
        await _actions.changed();
        if (mounted && _current) _close();
      } else if (saved == null && widget.habit == null) {
        setState(() => _uncertain = false);
      } else {
        setState(
          () => _error = context.tr(
            "This habit changed. Close this form, refresh Habits and edit the saved version.",
          ),
        );
      }
    } catch (error) {
      if (mounted && _current) {
        setState(
          () => _error = repositoryReadMessage(
            error,
            context.tr("Could not check the saved habit. Please retry."),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    HabitActions? current;
    try {
      current = ref.watch(habitActionsProvider);
    } catch (_) {
      /* Show session state. */
    }
    if (!identical(current, _actions)) {
      return AlertDialog(
        title: Text(context.tr("Your account changed")),
        content: Text(context.tr("Close this form and reopen Habits.")),
        actions: [
          TextButton(onPressed: _close, child: Text(context.tr("Close"))),
        ],
      );
    }
    final enabled = !_busy && !_uncertain;
    HabitDocument? preview;
    if (_form.errors.isEmpty) {
      preview = _form.document(
        DocumentMetadata(id: 'preview', ownerId: _actions.repository.ownerId),
      );
    }
    Widget input(HabitField f, String label, {int? maxLines = 1}) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextFormField(
        key: _keys[f],
        controller: _inputs[f],
        enabled: enabled,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label),
        validator: (_) => context.validation(_errors[f]),
        onChanged: (_) => setState(() {}),
      ),
    );
    return PopScope(
      canPop: _allowExit || (!_busy && !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _cancel();
      },
      child: Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.habit == null
                        ? context.tr("Create habit")
                        : context.tr("Edit habit"),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  input(HabitField.title, context.tr("Habit title")),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _frequency,
                    isExpanded: true,
                    itemHeight: null,
                    decoration: InputDecoration(
                      labelText: context.tr("Frequency"),
                    ),
                    items: [
                      for (final option in [
                        'Daily',
                        'Weekly',
                        'Selected weekdays',
                      ])
                        DropdownMenuItem(
                          value: option,
                          child: Text(context.tr(option)),
                        ),
                    ],
                    onChanged: enabled
                        ? (frequency) => setState(() {
                            _frequency = frequency!;
                            if (_frequency == 'Daily') {
                              _days = {1, 2, 3, 4, 5, 6, 7};
                            }
                            if (_frequency == 'Weekly') {
                              final start = DateTime.tryParse(
                                '${_form.startDate.trim()}T00:00:00Z',
                              );
                              _days = {start?.weekday ?? 1};
                            }
                          })
                        : null,
                  ),
                  Padding(
                    key: _keys[HabitField.weekdays],
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _frequency == 'Daily'
                              ? context.tr("Every day · 7 days each week")
                              : _frequency == 'Weekly'
                              ? context.tr("Choose one weekday")
                              : context.tr("Select weekdays"),
                        ),
                        if (_frequency != 'Daily')
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (var day = 1; day <= 7; day++)
                                FilterChip(
                                  label: Text(
                                    context.tr(weekdayLabels[day - 1]),
                                  ),
                                  selected: _days.contains(day),
                                  onSelected: enabled
                                      ? (selected) => setState(() {
                                          if (_frequency == 'Weekly') {
                                            _days = {day};
                                          } else if (selected) {
                                            _days.add(day);
                                          } else {
                                            _days.remove(day);
                                          }
                                        })
                                      : null,
                                ),
                            ],
                          ),
                        if (_errors[HabitField.weekdays] != null)
                          Text(
                            context.feedback(_errors[HabitField.weekdays]!),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                      ],
                    ),
                  ),
                  input(HabitField.startDate, context.tr("Start date")),
                  Text(
                    context.tr(
                      "YYYY-MM-DD. Past and future start dates are allowed.",
                    ),
                  ),
                  input(HabitField.reminder, context.tr("Reminder time")),
                  Text(
                    context.tr(
                      "Optional 24-hour HH:mm. Leave blank for no reminder time.",
                    ),
                  ),
                  input(HabitField.timeZone, context.tr("Time zone")),
                  Text(
                    context.tr(
                      "Use an IANA zone, such as Africa/Cairo. The schedule follows this zone.",
                    ),
                  ),
                  input(HabitField.notes, context.tr("Notes"), maxLines: 3),
                  if (preview != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      context.tr("Schedule preview · {0}", [
                        context.feedback(HabitSchedule.frequency(preview)),
                      ]),
                    ),
                    Text(
                      HabitSchedule.next(
                        preview,
                        widget.now,
                      ).map((o) => o.date).join(' · '),
                    ),
                    Text(
                      preview.reminderMinute == null
                          ? context.tr("No reminder time")
                          : context.tr("Reminder time: {0} {1}", [
                              HabitSchedule.time(preview.reminderMinute),
                              preview.timeZone,
                            ]),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (_error != null) AppErrorBanner(message: _error!),
                  if (_busy) Text(context.tr("Saving habit…")),
                  if (_uncertain)
                    OutlinedButton(
                      onPressed: _busy ? null : _checkSaved,
                      child: Text(context.tr("Check saved habit")),
                    ),
                  FilledButton(
                    onPressed: enabled ? () => _save() : null,
                    child: Text(
                      widget.habit == null
                          ? context.tr("Create habit")
                          : context.tr("Save habit"),
                    ),
                  ),
                  if (widget.habit != null)
                    TextButton(
                      onPressed: enabled ? () => _save(archive: true) : null,
                      child: Text(context.tr("Archive habit")),
                    ),
                  TextButton(
                    onPressed: _busy ? null : _cancel,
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
}
