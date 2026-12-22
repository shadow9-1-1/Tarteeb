import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/domain/repository_failure.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../application/habit_completion_providers.dart';
import '../domain/habit_completion.dart';

class HabitProgressControl extends ConsumerWidget {
  const HabitProgressControl({
    required this.habit,
    required this.now,
    this.allowDateSelection = true,
    super.key,
  });
  final HabitDocument habit;
  final DateTime now;
  final bool allowDateSelection;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    try {
      final repo = ref.watch(habitCompletionRepositoryProvider);
      if (repo.ownerId != habit.metadata.ownerId) {
        return const SizedBox.shrink();
      }
      return _ProgressForm(
        key: ValueKey((repo, habit.metadata.id)),
        repo: repo,
        habit: habit,
        now: now,
        allowDateSelection: allowDateSelection,
      );
    } catch (_) {
      return Text(
        context.tr("Habit progress is unavailable. Refresh to try again."),
      );
    }
  }
}

class _ProgressForm extends ConsumerStatefulWidget {
  const _ProgressForm({
    required this.repo,
    required this.habit,
    required this.now,
    required this.allowDateSelection,
    super.key,
  });
  final HabitCompletionRepository repo;
  final HabitDocument habit;
  final DateTime now;
  final bool allowDateSelection;
  @override
  ConsumerState<_ProgressForm> createState() => _ProgressFormState();
}

class _ProgressFormState extends ConsumerState<_ProgressForm> {
  late final _date = TextEditingController(
    text: HabitProgress.today(widget.habit, widget.now),
  );
  bool _busy = false, _followToday = true;
  String? _error;
  ({String date, bool completed})? _uncertain;
  @override
  void dispose() {
    _date.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _ProgressForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_followToday && !_busy && _uncertain == null) {
      _date.text = HabitProgress.today(widget.habit, widget.now);
    }
  }

  bool get _current {
    if (!mounted) return false;
    try {
      return identical(
        widget.repo,
        ref.read(habitCompletionRepositoryProvider),
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> _save(bool completed) async {
    if (_busy || _uncertain != null) return;
    final date = _date.text.trim();
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repo.setCompleted(
        widget.habit,
        date,
        completed,
        now: widget.now,
      );
      if (!_current) return;
      ref.invalidate(habitCompletionsProvider(widget.habit.metadata.id));
    } catch (error) {
      if (!_current) return;
      setState(() {
        _error = repositoryWriteMessage(
          error,
          context.tr("Completion could not be saved. Please retry."),
        );
        if (error is RepositoryFailure && error.writeMayHaveCommitted) {
          _uncertain = (date: date, completed: completed);
        }
      });
    } finally {
      if (_current) setState(() => _busy = false);
    }
  }

  Future<void> _checkSaved() async {
    if (_busy || _uncertain == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repo.list(widget.habit.metadata.id);
      if (!_current) return;
      // Re-read authoritative state before enabling another toggle. Both saved
      // and not-saved outcomes are safe because the write has a canonical key.
      setState(() => _uncertain = null);
      ref.invalidate(habitCompletionsProvider(widget.habit.metadata.id));
    } catch (error) {
      if (_current) {
        setState(
          () => _error = repositoryReadMessage(
            error,
            context.tr("Could not check completion. Please retry."),
          ),
        );
      }
    } finally {
      if (_current) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(habitCompletionsProvider(widget.habit.metadata.id));
    if (state.isLoading) return Text(context.tr("Loading habit progress…"));
    if (state.hasError) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            repositoryReadMessage(
              state.error!,
              context.tr("Habit progress could not be loaded."),
            ),
          ),
          TextButton(
            onPressed: () => ref.invalidate(
              habitCompletionsProvider(widget.habit.metadata.id),
            ),
            child: Text(context.tr("Retry habit progress")),
          ),
        ],
      );
    }
    final logs = state.requireValue;
    final date = _date.text.trim();
    final completed = logs.any((log) => log.date == date && log.completed);
    final error = HabitProgress.dateError(widget.habit, date, widget.now);
    final enabled = !_busy && _uncertain == null;
    final streak = HabitProgress.streak(widget.habit, logs, widget.now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Text(
          context.tr("Current streak: {0} {1}", [
            streak,
            context.tr(streak == 1 ? 'scheduled day' : 'scheduled days'),
          ]),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (widget.allowDateSelection) ...[
          TextFormField(
            controller: _date,
            enabled: enabled,
            decoration: InputDecoration(
              labelText: context.tr("Completion date"),
              helperText: context.tr("YYYY-MM-DD · {0}", [
                widget.habit.timeZone,
              ]),
              errorText: context.validation(error),
            ),
            onChanged: (_) => setState(() {
              _followToday = false;
              _error = null;
            }),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: enabled
                  ? () => setState(() {
                      _followToday = true;
                      _date.text = HabitProgress.today(
                        widget.habit,
                        widget.now,
                      );
                    })
                  : null,
              child: Text(context.tr("Use today")),
            ),
          ),
        ] else if (error != null)
          Text(context.feedback(error)),
        if (completed)
          Text(context.tr("Completed on {0}", [context.displayDate(date)]))
        else if (error == null)
          Text(context.tr("Not completed on {0}", [context.displayDate(date)])),
        if (_error != null)
          Text(
            context.feedback(_error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_busy) Text(context.tr("Saving completion…")),
        if (_uncertain != null)
          OutlinedButton(
            onPressed: _busy ? null : _checkSaved,
            child: Text(context.tr("Check saved completion")),
          ),
        if (_uncertain == null)
          FilledButton.tonal(
            onPressed:
                enabled &&
                    !widget.habit.archived &&
                    (completed || error == null)
                ? () => _save(!completed)
                : null,
            child: Text(
              completed
                  ? context.tr("Undo completion")
                  : context.tr("Mark complete"),
            ),
          ),
      ],
    );
  }
}
