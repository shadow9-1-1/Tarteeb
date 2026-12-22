import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/domain/repository_failure.dart';
import '../../../../core/state/app_clock.dart';
import '../../../../core/state/repository_async.dart';
import '../../../../core/widgets/repository_error.dart';
import '../../tasks/application/task_actions.dart';
import '../application/calendar_view_model.dart';
import '../domain/calendar_repository.dart';
import '../domain/free_intervals.dart';
import '../domain/task_suggestion.dart';
import 'schedule_span.dart';

class TaskSuggestionDialog extends ConsumerStatefulWidget {
  const TaskSuggestionDialog({
    required this.choices,
    required this.calendar,
    required this.busyEntries,
    super.key,
  });
  final List<TaskSuggestion> choices;
  final CalendarRepository calendar;
  final BusyEntries busyEntries;

  @override
  ConsumerState<TaskSuggestionDialog> createState() =>
      _TaskSuggestionDialogState();
}

class _TaskSuggestionDialogState extends ConsumerState<TaskSuggestionDialog> {
  late final _actions = ref.read(taskActionsProvider);
  int _index = 0;
  bool _busy = false, _uncertain = false, _stale = false;
  String? _error;

  bool get _current =>
      mounted &&
      identical(widget.calendar, ref.read(calendarRepositoryProvider)) &&
      identical(_actions, ref.read(taskActionsProvider));

  void _expired() {
    _stale = true;
    _error = context.tr(
      "The task or schedule changed. Check availability again for a new preview.",
    );
    ref.invalidate(calendarRecordsProvider(widget.choices[_index].task.mode));
  }

  Future<void> _confirm() async {
    if (_busy || _stale || !_current) return;
    final choice = widget.choices[_index];
    setState(() {
      _busy = true;
      _error = null;
    });
    var writing = false;
    try {
      final latest = await widget.calendar.read(choice.task.mode);
      if (!mounted || !_current) return;
      if (_uncertain) {
        // Only reconcile the original write. Never issue it again on retry.
        if (!choice.isSaved(latest)) {
          _expired();
          _error = context.tr(
            "The proposed time could not be verified. Refresh your calendar before trying again.",
          );
          return;
        }
        await _actions.scheduleChanged(choice.task.mode);
      } else {
        if (!choice.canApply(
          latest,
          widget.busyEntries,
          ref.read(appClockProvider)(),
        )) {
          _expired();
          return;
        }
        writing = true;
        await _actions.applySuggestion(choice);
      }
      if (mounted && _current) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted || !_current) return;
      final failure = repositoryFailure(error);
      if (writing && failure.writeMayHaveCommitted) {
        _uncertain = true;
        _error = context.tr(
          "The save was not confirmed. Check the saved time before trying again.",
        );
      } else if (failure.kind == FailureKind.conflict ||
          failure.kind == FailureKind.notFound) {
        _expired();
      } else {
        _error = writing
            ? repositoryWriteMessage(
                error,
                context.tr("The time could not be saved. Try again."),
              )
            : repositoryReadMessage(
                error,
                context.tr("Could not check the calendar. Try again."),
              );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final choices = widget.choices;
    final current =
        identical(widget.calendar, ref.watch(calendarRepositoryProvider)) &&
        identical(_actions, ref.watch(taskActionsProvider));
    final choice = choices[_index];
    final task = choice.task;
    final theme = Theme.of(context);
    final locked = _busy || _uncertain || _stale;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(context.tr("Review suggestion")),
        content: !current
            ? Text(context.tr("Your account changed. Reopen the calendar."))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  if (choices.length > 1)
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: _index,
                      decoration: InputDecoration(
                        labelText: context.tr("Pending task"),
                      ),
                      items: [
                        for (var i = 0; i < choices.length; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Text(
                              '${i + 1}. ${choices[i].task.title}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: locked
                          ? null
                          : (i) {
                              if (i != null) {
                                setState(() {
                                  _index = i;
                                  _error = null;
                                });
                              }
                            },
                    ),
                  Text(task.title, style: theme.textTheme.titleMedium),
                  Text(context.tr("Time zone: {0}", [choice.zone])),
                  Text(
                    context.tr("Current time"),
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    choice.movesTask
                        ? scheduleSpan(
                            task.startsAt!,
                            task.endsAt!,
                            choice.zone,
                          )
                        : context.tr("Unscheduled"),
                  ),
                  Text(
                    context.tr("Proposed time"),
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(scheduleSpan(choice.start, choice.end, choice.zone)),
                  if (choice.usesDefault)
                    Text(
                      context.tr(
                        "No estimate set. This suggestion uses 25 minutes.",
                      ),
                    ),
                  Text(
                    context.tr(
                      "Only this task’s scheduled time will change. Deadlines and other events stay in place.",
                    ),
                  ),
                  if (_error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        context.feedback(_error!),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  if (_busy) const LinearProgressIndicator(),
                ],
              ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: Text(
              _stale || !current || _uncertain
                  ? context.tr("Close")
                  : context.tr("Cancel"),
            ),
          ),
          if (current && !_stale)
            FilledButton(
              onPressed: _busy ? null : _confirm,
              child: Text(
                _uncertain
                    ? context.tr("Check saved time")
                    : choice.movesTask
                    ? context.tr("Confirm move")
                    : context.tr("Confirm schedule"),
              ),
            ),
        ],
      ),
    );
  }
}
