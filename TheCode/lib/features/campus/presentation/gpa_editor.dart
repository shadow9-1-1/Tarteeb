import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/gpa_provider.dart';
import '../domain/course_form.dart';
import '../domain/gpa.dart';

class GpaEditor extends ConsumerStatefulWidget {
  const GpaEditor({required this.estimate, this.course, super.key});
  final GpaEstimate estimate;
  final CourseDocument? course;
  @override
  ConsumerState<GpaEditor> createState() => _GpaEditorState();
}

class _ScaleRow {
  _ScaleRow(String grade, String value)
    : label = TextEditingController(text: grade),
      points = TextEditingController(text: value);
  final TextEditingController label, points;
  void dispose() {
    label.dispose();
    points.dispose();
  }
}

class _GpaEditorState extends ConsumerState<GpaEditor> {
  final _rows = <_ScaleRow>[];
  final _credits = TextEditingController();
  final _errorKey = GlobalKey();
  String? _grade, _error;
  bool _busy = false, _reload = false;

  @override
  void initState() {
    super.initState();
    final course = widget.course;
    if (course == null) {
      _loadScale(widget.estimate.scale);
    } else {
      _grade = course.grade;
      if (course.credits != null) _credits.text = gpaNumber(course.credits!);
    }
  }

  void _loadScale(Map<String, double> scale) {
    for (final row in _rows) {
      row.dispose();
    }
    _rows
      ..clear()
      ..addAll(scale.entries.map((e) => _ScaleRow(e.key, gpaNumber(e.value))));
  }

  @override
  void dispose() {
    _credits.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || _reload) return;
    final data = widget.estimate;
    final course = widget.course;
    final repositories = ref.read(planningRepositoriesProvider);
    if (repositories.profile.ownerId != data.profile.metadata.ownerId) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (course == null) {
        final scale = parseScale(
          _rows.map((row) => (row.label.text, row.points.text)),
        );
        await repositories.profile.update(data.updateScale(scale));
        if (!mounted ||
            !identical(repositories, ref.read(planningRepositoriesProvider))) {
          return;
        }
        ref.invalidate(profileProvider);
        ref.invalidate(gpaProvider);
      } else {
        final text = _credits.text.trim();
        final error = CourseForm({CourseField.credits: text})
            .error(CourseField.credits);
        if (error != null) throw FormatException(error);
        final submitted = data.updateGrade(
          course,
          _grade,
          double.tryParse(text),
        );
        final mutation = courses.mutations(TaskMode.campus);
        final saved = await ref.read(mutation.notifier).update(submitted);
        if (!mounted ||
            !identical(repositories, ref.read(planningRepositoriesProvider))) {
          return;
        }
        if (saved == null) {
          throw ref.read(mutation).error ?? StateError('Save unavailable');
        }
      }
      if (mounted) Navigator.pop(context);
    } on FormatException catch (error) {
      _error = error.message;
    } catch (error) {
      final failure = repositoryFailure(error);
      _reload =
          failure.writeMayHaveCommitted ||
          failure.kind == FailureKind.conflict ||
          failure.kind == FailureKind.notFound;
      _error = repositoryWriteMessage(
        error,
        'Could not save your changes. Try again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
      if (mounted && _error != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = _errorKey.currentContext;
          if (target != null) Scrollable.ensureVisible(target, alignment: 1);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(courses.mutations(TaskMode.campus));
    final course = widget.course;
    bool sameOwner;
    try {
      sameOwner =
          ref.watch(planningRepositoriesProvider).profile.ownerId ==
          widget.estimate.profile.metadata.ownerId;
    } catch (_) {
      sameOwner = false;
    }
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(12),
        title: Text(
          course == null ? 'Configure grading scale' : 'Grade and credits',
        ),
        content: SizedBox(
          width: 470,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (!sameOwner)
                const Text('Your account changed. Reopen the GPA estimator.')
              else if (course == null)
                ..._scaleFields()
              else ...[
                Text('${course.code} · ${course.title} · ${course.term}'),
                TextField(
                  key: const ValueKey('gpa-credits'),
                  controller: _credits,
                  enabled: !_busy && !_reload,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Credits',
                    helperText: '0–30 · Updates course credits',
                  ),
                ),
                const Text('Grade'),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final entry in widget.estimate.scale.entries)
                      ChoiceChip(
                        label: Text('${entry.key} · ${gpaNumber(entry.value)}'),
                        selected: _grade == entry.key,
                        onSelected: _busy || _reload
                            ? null
                            : (_) => setState(() => _grade = entry.key),
                      ),
                    ChoiceChip(
                      label: const Text('Ungraded'),
                      selected: _grade == null,
                      onSelected: _busy || _reload
                          ? null
                          : (_) => setState(() => _grade = null),
                    ),
                  ],
                ),
                if (_grade != null &&
                    !widget.estimate.scale.containsKey(_grade))
                  Text(
                    'Grade $_grade is outside your current scale. Choose another grade or Ungraded.',
                  ),
              ],
              if (_error != null && sameOwner)
                AppErrorBanner(key: _errorKey, message: _error!),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          if (sameOwner && _reload)
            FilledButton(
              onPressed: () {
                ref.invalidate(gpaProvider);
                Navigator.pop(context);
              },
              child: const Text('Reload saved data'),
            )
          else if (sameOwner)
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(
                _busy
                    ? 'Saving…'
                    : course == null
                    ? 'Save scale'
                    : 'Save grade',
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _scaleFields() {
    final enabled = !_busy && !_reload;
    return [
      const Text(
        'Use 2–16 grades and assign 0–100 points to each. The highest point value sets the scale.',
      ),
      const Text(
        'Removing a grade excludes its courses until you restore it or change their grades.',
      ),
      for (var i = 0; i < _rows.length; i++)
        Row(
          key: ObjectKey(_rows[i]),
          children: [
            Expanded(
              child: TextField(
                key: ValueKey('gpa-label-$i'),
                controller: _rows[i].label,
                enabled: enabled,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Grade'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: ValueKey('gpa-points-$i'),
                controller: _rows[i].points,
                enabled: enabled,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Points'),
              ),
            ),
            IconButton(
              tooltip: 'Remove grade ${i + 1}',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: !enabled || _rows.length <= 2
                  ? null
                  : () => setState(() => _rows.removeAt(i).dispose()),
            ),
          ],
        ),
      Wrap(
        spacing: 8,
        children: [
          TextButton.icon(
            onPressed: !enabled || _rows.length >= 16
                ? null
                : () => setState(() => _rows.add(_ScaleRow('', ''))),
            icon: const Icon(Icons.add),
            label: const Text('Add grade'),
          ),
          TextButton(
            onPressed: enabled
                ? () => setState(() => _loadScale(defaultGradingScale))
                : null,
            child: const Text('Restore 4.0 scale'),
          ),
        ],
      ),
    ];
  }
}
