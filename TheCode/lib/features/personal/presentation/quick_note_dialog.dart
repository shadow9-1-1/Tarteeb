import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/quick_note_providers.dart';

Future<void> showQuickNoteDialog(
  BuildContext context,
  ModeRepository<QuickNoteDocument> repository, {
  QuickNoteDocument? note,
  String? taskId,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _QuickNoteDialog(repository, note, taskId),
);

class _QuickNoteDialog extends ConsumerStatefulWidget {
  const _QuickNoteDialog(this.repository, this.note, this.taskId);
  final ModeRepository<QuickNoteDocument> repository;
  final QuickNoteDocument? note;
  final String? taskId;
  @override
  ConsumerState<_QuickNoteDialog> createState() => _QuickNoteDialogState();
}

class _QuickNoteDialogState extends ConsumerState<_QuickNoteDialog> {
  final _form = GlobalKey<FormState>();
  late final _body = TextEditingController(text: widget.note?.body);
  late String _task =
      (widget.note == null ? widget.taskId : widget.note!.taskId) ?? '';
  DocumentMetadata? _draft;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (!identical(
        ref.read(quickNoteRepositoryProvider),
        widget.repository,
      )) {
        return;
      }
      _draft ??= widget.note?.metadata ?? widget.repository.newMetadata();
      await saveQuickNote(
        widget.repository,
        QuickNoteDocument(
          metadata: _draft!,
          body: _body.text,
          taskId: _task.isEmpty ? null : _task,
        ),
      );
      if (!mounted) return;
      ref.invalidate(quickNotesProvider);
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      if (_task.isNotEmpty) ref.invalidate(tasksProvider(TaskMode.personal));
      setState(() {
        _saving = false;
        _error = repositoryWriteMessage(
          error,
          context.tr("Could not save your note. Try again."),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!identical(ref.watch(quickNoteRepositoryProvider), widget.repository)) {
      return AlertDialog(
        title: Text(context.tr("Your account changed")),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr("Close")),
          ),
        ],
      );
    }
    final state = ref.watch(tasksProvider(TaskMode.personal));
    final tasks =
        (state.asData?.value ?? const <Task>[])
            .where((t) => t.mode == TaskMode.personal)
            .toList()
          ..sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          );
    final missing = _task.isNotEmpty && !tasks.any((t) => t.id == _task);
    final titles = <String>{}, duplicates = <String>{};
    for (final task in tasks) {
      if (!titles.add(task.title)) duplicates.add(task.title);
    }
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          widget.note == null
              ? context.tr("New note")
              : context.tr("Edit note"),
        ),
        content: Form(
          key: _form,
          child: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _body,
                  enabled: !_saving,
                  minLines: 3,
                  maxLines: 7,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: context.tr("Note"),
                    alignLabelWithHint: true,
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return context.tr("Enter a note.");
                    if (text.length > QuickNoteDocument.maxLength) {
                      return context.tr("Use 10,000 characters or fewer.");
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  itemHeight: null,
                  initialValue: _task,
                  decoration: InputDecoration(
                    labelText: context.tr("Link to task (optional)"),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(context.tr("No task")),
                    ),
                    if (missing)
                      DropdownMenuItem(
                        value: _task,
                        enabled: false,
                        child: Text(
                          state.isLoading
                              ? context.tr("Loading…")
                              : context.tr("Task unavailable"),
                        ),
                      ),
                    for (final task in tasks)
                      DropdownMenuItem(
                        value: task.id,
                        child: Text(
                          duplicates.contains(task.title)
                              ? '${task.title} · ${task.id}'
                              : task.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _task = value ?? ''),
                ),
                if (state.hasError)
                  TextButton(
                    onPressed: () =>
                        ref.invalidate(tasksProvider(TaskMode.personal)),
                    child: Text(context.tr("Retry loading tasks")),
                  )
                else if (state.isLoading)
                  const LinearProgressIndicator()
                else if (missing)
                  Text(
                    context.tr(
                      "Choose another task or select No task to keep this note independently.",
                    ),
                  )
                else if (tasks.isEmpty)
                  Text(
                    context.tr(
                      "No Personal tasks yet. You can save this note on its own.",
                    ),
                  ),
                if (!missing && widget.taskId != null && _task != widget.taskId)
                  Text(
                    context.tr("After saving, find this note in All notes."),
                  ),
                if (_error case final message?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: Text(context.tr("Cancel")),
          ),
          FilledButton(
            onPressed: _saving || missing ? null : _save,
            child: Text(
              _saving ? context.tr("Saving…") : context.tr("Save note"),
            ),
          ),
        ],
      ),
    );
  }
}
