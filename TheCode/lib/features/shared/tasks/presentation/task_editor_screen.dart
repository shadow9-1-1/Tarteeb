import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_confirmation_sheet.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../../core/widgets/repository_error.dart';
import '../../../../core/widgets/app_loader.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../application/task_actions.dart';
import '../application/task_providers.dart';
import '../domain/task.dart';
import '../domain/task_mode.dart';
import 'task_navigation.dart';
import 'task_page.dart';
import 'task_due_date_field.dart';

class TaskEditorScreen extends ConsumerWidget {
  const TaskEditorScreen({required this.mode, this.taskId, super.key});
  final TaskMode mode;
  final String? taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (taskId == null) {
      return TaskPage(child: _TaskEditor(mode: mode));
    }
    return TaskPage(
      child: ref
          .watch(taskProvider((mode, taskId!)))
          .when(
            skipLoadingOnRefresh: false,
            loading: () => const AppLoader(label: 'Loading task'),
            error: (error, _) => RepositoryError(
              error: error,
              fallback: 'Task could not be loaded. Please try again.',
              retryLabel: 'Retry',
              onRetry: () => ref.invalidate(tasksProvider(mode)),
            ),
            data: (task) => task == null
                ? AppEmptyState(
                    title: 'Task not found',
                    message: 'It may belong to another mode or a previous app session.',
                    actionLabel: 'Back to tasks',
                    onAction: () => context.go(TaskNavigation.list(mode)),
                  )
                : _TaskEditor(
                    key: ValueKey((mode, task.id)),
                    mode: mode,
                    original: task,
                  ),
          ),
    );
  }
}

class _TaskEditor extends ConsumerStatefulWidget {
  const _TaskEditor({required this.mode, this.original, super.key});
  final TaskMode mode;
  final Task? original;

  @override
  ConsumerState<_TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends ConsumerState<_TaskEditor> {
  final _form = GlobalKey<FormState>();
  final _titleKey = GlobalKey();
  final _dueDateKey = GlobalKey();
  final _notesKey = GlobalKey();
  final _titleFocus = FocusNode();
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late final TextEditingController _dueDate;
  late TaskPriority _priority;
  late TaskStatus _status;
  bool _saving = false;
  bool _confirming = false;
  bool _allowExit = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.original?.title ?? '');
    _notes = TextEditingController(text: widget.original?.notes ?? '');
    _dueDate = TextEditingController(
      text: widget.original?.editableDueDate ?? '',
    );
    _priority = widget.original?.priority ?? TaskPriority.normal;
    _status = widget.original?.status ?? TaskStatus.toDo;
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _dueDate.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _title.text != (widget.original?.title ?? '') ||
      _notes.text != (widget.original?.notes ?? '') ||
      _dueDate.text != (widget.original?.editableDueDate ?? '') ||
      _priority != (widget.original?.priority ?? TaskPriority.normal) ||
      _status != (widget.original?.status ?? TaskStatus.toDo);

  String get _returnPath => widget.original == null
      ? TaskNavigation.list(widget.mode)
      : TaskNavigation.detail(widget.mode, widget.original!.id);

  Future<void> _cancel() async {
    if (_saving || _confirming) return;
    _confirming = true;
    final discard =
        !_dirty ||
        await showAppConfirmationSheet(
          context: context,
          title: 'Discard changes?',
          message: 'Your unsaved task changes will be lost.',
          confirmLabel: 'Discard changes',
          cancelLabel: 'Keep editing',
          destructive: true,
        );
    _confirming = false;
    if (discard && mounted) {
      setState(() => _allowExit = true);
      context.go(_returnPath);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_form.currentState!.validate()) {
      final GlobalKey invalidKey;
      if (validateTaskTitle(_title.text) != null) {
        _titleFocus.requestFocus();
        invalidKey = _titleKey;
      } else if (validateTaskDueDate(_dueDate.text.trim()) != null) {
        invalidKey = _dueDateKey;
      } else {
        invalidKey = _notesKey;
      }
      await Scrollable.ensureVisible(invalidKey.currentContext!);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final task = await ref
          .read(taskActionsProvider)
          .save(
            mode: widget.mode,
            original: widget.original,
            title: _title.text,
            notes: _notes.text,
            priority: _priority,
            status: _status,
            dueDate: _dueDate.text.trim().isEmpty ? null : _dueDate.text.trim(),
            dueDateChanged:
                _dueDate.text.trim() !=
                (widget.original?.editableDueDate ?? ''),
          );
      if (!mounted) return;
      setState(() {
        _allowExit = true;
        _saving = false;
      });
      final messenger = ScaffoldMessenger.of(context);
      context.go(
        widget.original == null
            ? TaskNavigation.list(widget.mode)
            : TaskNavigation.detail(widget.mode, task.id),
      );
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.original == null ? 'Task created.' : 'Task updated.',
            ),
          ),
        );
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = repositoryWriteMessage(
            error,
            'Task could not be saved. Your changes are still here. Please try again.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_saving && (_allowExit || !_dirty),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _cancel();
      },
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _saving ? null : _cancel,
                icon: const Icon(Icons.arrow_back),
                label: Text(
                  widget.original == null ? 'Back to tasks' : 'Back to task',
                ),
              ),
            ),
            Semantics(
              header: true,
              child: Text(
                widget.original == null ? 'Create task' : 'Edit task',
                style: theme.textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              ref.watch(persistentTasksEnabledProvider)
                  ? '${TaskNavigation.label(widget.mode)} · Saved to your private account'
                  : '${TaskNavigation.label(widget.mode)} · Saved in memory until restart',
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              key: _titleKey,
              label: 'Task title',
              hintText: 'What would you like to do?',
              controller: _title,
              focusNode: _titleFocus,
              validator: validateTaskTitle,
              textInputAction: TextInputAction.next,
              maxLines: null,
              enabled: !_saving,
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: AppSpacing.lg),
            TaskDueDateField(
              key: _dueDateKey,
              controller: _dueDate,
              enabled: !_saving,
              onChanged: () => setState(() => _error = null),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              key: _notesKey,
              label: 'Notes (optional)',
              helperText: 'Add a little context or a next step.',
              controller: _notes,
              validator: validateTaskNotes,
              maxLines: 4,
              enabled: !_saving,
              keyboardType: TextInputType.multiline,
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Priority', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final priority in TaskPriority.values)
                  ChoiceChip(
                    label: Text(priority.label, maxLines: 3),
                    selected: _priority == priority,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _priority = priority),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Status', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final status in TaskStatus.values)
                  ChoiceChip(
                    label: Text(status.label, maxLines: 3),
                    selected: _status == status,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _status = status),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.lg),
              AppErrorBanner(message: _error!),
            ],
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: widget.original == null ? 'Create task' : 'Save changes',
              onPressed: _save,
              isLoading: _saving,
              loadingLabel: 'Saving task',
            ),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.text,
              onPressed: _saving ? null : _cancel,
            ),
          ],
        ),
      ),
    );
  }
}
