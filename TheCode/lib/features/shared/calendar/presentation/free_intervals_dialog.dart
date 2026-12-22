import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/state/app_clock.dart';
import '../../../../core/widgets/repository_error.dart';
import '../../planning/domain/planning_records.dart';
import '../../tasks/domain/task_deadline.dart';
import '../../tasks/domain/task_mode.dart';
import '../application/calendar_view_model.dart';
import '../domain/calendar.dart';
import '../domain/calendar_repository.dart';
import '../domain/free_intervals.dart';
import '../domain/task_suggestion.dart';
import 'task_suggestion_dialog.dart';

Future<void> showFreeIntervals(
  BuildContext context,
  WidgetRef ref,
  CalendarPage page,
  BusyEntries busyEntries,
) {
  final repository = ref.read(calendarRepositoryProvider);
  return showDialog<void>(
    context: context,
    builder: (_) => _FreeIntervalsDialog(page, repository, busyEntries),
  );
}

class _FreeIntervalsDialog extends ConsumerStatefulWidget {
  const _FreeIntervalsDialog(this.page, this.repository, this.busyEntries);
  final CalendarPage page;
  final CalendarRepository repository;
  final BusyEntries busyEntries;

  @override
  ConsumerState<_FreeIntervalsDialog> createState() =>
      _FreeIntervalsDialogState();
}

class _FreeIntervalsDialogState extends ConsumerState<_FreeIntervalsDialog> {
  late String _date = TaskDeadline.dateKey(widget.page.selection.date);
  String _from = '08:00', _until = '17:00';
  String? _error;
  TimeInterval? _window;

  void _clear() {
    if (_error == null && _window == null) return;
    setState(() {
      _error = null;
      _window = null;
    });
  }

  void _search() {
    FocusScope.of(context).unfocus();
    try {
      final window = FreeIntervals.window(
        date: _date.trim(),
        from: _from.trim(),
        until: _until.trim(),
        zone: widget.page.timeZone,
      );
      // Refresh the underlying calendar too. A failed refresh must never
      // display old data as a new availability result.
      ref.invalidate(calendarRecordsProvider(widget.page.mode));
      setState(() {
        _error = null;
        _window = window;
      });
    } on FormatException catch (e) {
      setState(() {
        _error = e.message;
        _window = null;
      });
    }
  }

  Future<void> _preview(PlanningRecords records, TimeInterval gap) async {
    final choices = TaskSuggestion.forGap(
      records,
      widget.page.mode,
      gap,
      ref.read(appClockProvider)(),
    );
    if (choices.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(context.tr("No task fits this interval")),
          content: Text(
            context.tr(
              "Choose a longer future interval or add an open task. Tasks with separate linked blocks are excluded.",
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.tr("Close")),
            ),
          ],
        ),
      );
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => TaskSuggestionDialog(
        choices: choices,
        calendar: widget.repository,
        busyEntries: widget.busyEntries,
      ),
    );
    if (mounted &&
        saved == true &&
        identical(widget.repository, ref.read(calendarRepositoryProvider))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr("Task schedule saved."))),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!identical(widget.repository, ref.watch(calendarRepositoryProvider))) {
      return AlertDialog(
        scrollable: true,
        content: Text(
          context.tr(
            "Your account changed. Reopen the calendar to check availability.",
          ),
        ),
        actions: [_close()],
      );
    }
    final page = widget.page;
    final records = _window == null
        ? null
        : ref.watch(calendarRecordsProvider(page.mode));
    final loading = records?.isLoading ?? false;
    final theme = Theme.of(context);
    Widget input(
      String label,
      String value,
      ValueChanged<String> update, {
      String? hint,
    }) => TextFormField(
      enabled: !loading,
      initialValue: value,
      decoration: InputDecoration(labelText: label, hintText: hint),
      keyboardType: TextInputType.datetime,
      onChanged: (text) {
        update(text);
        _clear();
      },
    );

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      page.mode == TaskMode.personal
                          ? context.tr("Working hours")
                          : context.tr("Study hours"),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  _close(),
                ],
              ),
              Text(context.tr("Time zone: {0}", [page.timeZone])),
              const SizedBox(height: 16),
              input(
                context.tr("Date"),
                _date,
                (s) => _date = s,
                hint: 'YYYY-MM-DD',
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide =
                      constraints.maxWidth >=
                      MediaQuery.textScalerOf(context).scale(250);
                  final width = wide
                      ? (constraints.maxWidth - 12) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: width,
                        child: input(
                          context.tr("Start time"),
                          _from,
                          (s) => _from = s,
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: input(
                          context.tr("End time"),
                          _until,
                          (s) => _until = s,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  "Use 24-hour time. End at 24:00 to include the rest of the day.",
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: loading ? null : _search,
                child: Text(
                  loading
                      ? context.tr("Checking calendar…")
                      : records?.hasError == true
                      ? context.tr("Retry search")
                      : context.tr("Check availability"),
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: _error != null
                    ? Text(
                        context.feedback(_error!),
                        style: TextStyle(color: theme.colorScheme.error),
                      )
                    : records == null
                    ? const SizedBox.shrink()
                    : records.when(
                        skipLoadingOnRefresh: false,
                        loading: () => const LinearProgressIndicator(),
                        error: (error, _) => Text(
                          repositoryReadMessage(
                            error,
                            context.tr(
                              "Availability could not be checked. Please try again.",
                            ),
                          ),
                        ),
                        data: (snapshot) {
                          final w = _window!;
                          final busy = widget.busyEntries(
                            snapshot,
                            w.start,
                            w.end,
                          );
                          return _Results(
                            w,
                            FreeIntervals.between(w.start, w.end, busy),
                            page.timeZone,
                            (gap) => _preview(snapshot, gap),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _close() => IconButton(
    tooltip: context.tr("Close"),
    icon: const Icon(Icons.close),
    onPressed: () => Navigator.of(context).pop(),
  );
}

class _Results extends StatelessWidget {
  const _Results(this.window, this.intervals, this.zone, this.preview);
  final ValueChanged<TimeInterval> preview;
  final TimeInterval window;
  final List<TimeInterval> intervals;
  final String zone;

  String _clock(DateTime instant) {
    final local = CalendarCalculator.local(instant, zone);
    String two(int n) => n.toString().padLeft(2, '0');
    final seconds = local.second == 0 ? '' : ':${two(local.second)}';
    final time = calendarDate(local) != calendarDate(window.start)
        ? '24:00'
        : '${two(local.hour)}:${two(local.minute)}$seconds';
    if (window.start.timeZoneOffset == window.end.timeZoneOffset) return time;
    final offset = local.timeZoneOffset.inMinutes;
    return '$time UTC${offset < 0 ? '-' : '+'}${two(offset.abs() ~/ 60)}:${two(offset.abs() % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    if (intervals.isEmpty) {
      return Text(
        context.tr(
          "No free time in these hours. Try another date or a wider range.",
        ),
      );
    }
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr("Free intervals ({0})", [intervals.length]),
          style: theme.textTheme.titleMedium,
        ),
        for (final interval in intervals)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${_clock(interval.start)} – ${_clock(interval.end)}',
                  style: theme.textTheme.bodyLarge,
                ),
                TextButton(
                  onPressed: () => preview(interval),
                  child: Text(context.tr("Preview tasks")),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
