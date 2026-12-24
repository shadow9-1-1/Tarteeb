import '../../settings/presentation/language_menu.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_confirmation_sheet.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../../core/widgets/repository_error.dart';
import '../../../../core/widgets/app_loader.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/app_interval_fields.dart';
import '../../../../core/domain/field_validation.dart';
import '../application/task_editor_view_model.dart';
import '../application/task_actions.dart';
import '../application/task_feedback_view_model.dart';
import '../application/task_providers.dart';
import '../domain/task.dart';
import '../domain/task_mode.dart';
import 'task_navigation.dart';
import 'task_page.dart';
import 'task_due_date_field.dart';
import 'task_checklist_editor.dart';
import 'task_attribute_fields.dart';
import 'task_schedule_check.dart';
export 'task_schedule_check.dart';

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
            loading: () => AppLoader(label: context.tr("Loading task")),
            error: (error, _) => RepositoryError(
              error: error,
              fallback: context.tr(
                "Task could not be loaded. Please try again.",
              ),
              retryLabel: context.tr("Retry"),
              onRetry: () => ref.invalidate(tasksProvider(mode)),
            ),
            data: (task) => task == null
                ? AppEmptyState(
                    title: context.tr("Task not found"),
                    message: context.tr(
                      "It may belong to another mode or a previous app session.",
                    ),
                    actionLabel: context.tr("Back to tasks"),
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
  final _checklistKey = GlobalKey();
  late List<ChecklistItem> _checklist;
  final _titleFocus = FocusNode();
  final _dueDateFocus = FocusNode();
  final _notesFocus = FocusNode();
  final _intervalKeys = {
    for (final field in IntervalField.values) field: GlobalKey(),
  };
  final _intervalFocus = {
    for (final field in IntervalField.values) field: FocusNode(),
  };
  late final Map<IntervalField, TextEditingController> _interval;
  late final Map<IntervalField, String> _initialInterval;
  bool _submitted = false;
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late final TextEditingController _category, _effort;
  late List<String> _tags;
  final _attributeKeys = {
    for (final field in [
      TaskEditorField.category,
      TaskEditorField.tags,
      TaskEditorField.estimatedMinutes,
    ])
      field: GlobalKey(),
  };
  final _attributeFocus = {
    for (final field in [
      TaskEditorField.category,
      TaskEditorField.estimatedMinutes,
    ])
      field: FocusNode(),
  };
  late final TextEditingController _dueDate;
  late TaskPriority _priority;
  late TaskStatus _status;
  late RepeatFrequency? _repeat;
  bool _saving = false;
  bool _confirming = false;
  bool _allowExit = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checklist = [...?widget.original?.checklist.items];
    _title = TextEditingController(text: widget.original?.title ?? '');
    _notes = TextEditingController(text: widget.original?.notes ?? '');
    _category = TextEditingController(text: widget.original?.category ?? '');
    _effort = TextEditingController(
      text: widget.original?.estimatedMinutes?.toString() ?? '',
    );
    _tags = [...?widget.original?.tags];
    _dueDate = TextEditingController(
      text: widget.original?.editableDueDate ?? '',
    );
    _priority = widget.original?.priority ?? TaskPriority.normal;
    _status = widget.original?.status ?? TaskStatus.toDo;
    _repeat = widget.original?.repeat?.frequency;
    _initialInterval = intervalInputFor(
      widget.original?.startsAt,
      widget.original?.endsAt,
    );
    _interval = {
      for (final entry in _initialInterval.entries)
        entry.key: TextEditingController(text: entry.value),
    };
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _category.dispose();
    _effort.dispose();
    for (final focus in _attributeFocus.values) {
      focus.dispose();
    }
    _dueDate.dispose();
    _titleFocus.dispose();
    _dueDateFocus.dispose();
    _notesFocus.dispose();
    for (final controller in _interval.values) {
      controller.dispose();
    }
    for (final focus in _intervalFocus.values) {
      focus.dispose();
    }
    super.dispose();
  }

  bool get _dirty =>
      _repeat != widget.original?.repeat?.frequency ||
      _attributesDirty ||
      !(widget.original?.checklist ?? const TaskChecklist.empty()).sameItems(
        _checklist,
      ) ||
      _interval.entries.any(
        (entry) => entry.value.text != _initialInterval[entry.key],
      ) ||
      _title.text != (widget.original?.title ?? '') ||
      _notes.text != (widget.original?.notes ?? '') ||
      _dueDate.text != (widget.original?.editableDueDate ?? '') ||
      _priority != (widget.original?.priority ?? TaskPriority.normal) ||
      _status != (widget.original?.status ?? TaskStatus.toDo);

  bool get _attributesDirty {
    final originalTags = widget.original?.tags ?? const <String>[];
    return _category.text != (widget.original?.category ?? '') ||
        _effort.text != (widget.original?.estimatedMinutes?.toString() ?? '') ||
        _tags.length != originalTags.length ||
        _tags.asMap().entries.any(
          (entry) => entry.value != originalTags[entry.key],
        );
  }

  TaskValidationState get _validation => const TaskEditorViewModel().validate(
    original: widget.original,
    title: _title.text,
    notes: _notes.text,
    category: _category.text,
    tags: _tags,
    estimatedMinutes: _effort.text,
    dueDate: _dueDate.text,
    repeating: _repeat != null,
    checklist: _checklist,
    schedule: {
      for (final entry in _interval.entries) entry.key: entry.value.text,
    },
  );

  void _changed() {
    setState(() => _error = null);
    // Revalidate dependent fields after submission, including end after start.
    if (_submitted) _form.currentState!.validate();
  }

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
          title: context.tr("Discard changes?"),
          message: context.tr("Your unsaved task changes will be lost."),
          confirmLabel: context.tr("Discard changes"),
          cancelLabel: context.tr("Keep editing"),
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
    ref.read(taskFeedbackProvider(widget.mode).notifier).clear();
    _submitted = true;
    final validation = _validation;
    if (!_form.currentState!.validate()) {
      final GlobalKey invalidKey;
      final field = validation.firstInvalid!;
      if (field == TaskEditorField.title) {
        _titleFocus.requestFocus();
        invalidKey = _titleKey;
      } else if (field == TaskEditorField.dueDate) {
        _dueDateFocus.requestFocus();
        invalidKey = _dueDateKey;
      } else if (field == TaskEditorField.notes) {
        _notesFocus.requestFocus();
        invalidKey = _notesKey;
      } else if (field == TaskEditorField.checklist) {
        FocusScope.of(context).unfocus();
        invalidKey = _checklistKey;
      } else if (_attributeKeys.containsKey(field)) {
        FocusScope.of(context).unfocus();
        _attributeFocus[field]?.requestFocus();
        invalidKey = _attributeKeys[field]!;
      } else {
        final intervalField = IntervalField.values.byName(field.name);
        _intervalFocus[intervalField]!.requestFocus();
        invalidKey = _intervalKeys[intervalField]!;
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      // Keep the title and its save action together after a blank submission.
      await Scrollable.ensureVisible(
        invalidKey.currentContext!,
        alignment: field == TaskEditorField.title ? .4 : 0,
      );
      return;
    }
    // Re-enabling fields after a failed write must not reopen the keyboard and
    // scroll away from the inline error and retry action.
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final changed = _interval.entries.any(
        (entry) => entry.value.text.trim() != _initialInterval[entry.key],
      );
      final start = validation.interval.start;
      final end = validation.interval.end;
      final check = scheduleCheckFor(ref, widget.mode);
      if (check != null &&
          _status != TaskStatus.completed &&
          start != null &&
          end != null &&
          (changed ||
              widget.original == null ||
              widget.original!.status == TaskStatus.completed)) {
        final confirmed = await check(
          context,
          ref,
          widget.original?.id,
          _title.text.trim(),
          start,
          end,
        );
        if (!mounted) return;
        if (!confirmed) {
          setState(() => _saving = false);
          return;
        }
      }
      final task = await ref
          .read(taskActionsProvider)
          .save(
            mode: widget.mode,
            original: widget.original,
            repeat: _repeat,
            clearRepeat: _repeat == null,
            title: _title.text,
            notes: _notes.text,
            attributes: _attributesDirty
                ? TaskAttributes(
                    category: _category.text,
                    tags: _tags,
                    estimatedMinutes: int.tryParse(_effort.text.trim()),
                  )
                : widget.original?.attributes,
            priority: _priority,
            status: _status,
            checklist:
                widget.mode == TaskMode.personal ||
                    widget.original?.isAssignment == true
                ? TaskChecklist(_checklist)
                : null,
            startsAt: validation.interval.start,
            endsAt: validation.interval.end,
            intervalChanged: changed,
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
      ref
          .read(taskFeedbackProvider(widget.mode).notifier)
          .show(widget.original == null ? 'Task created.' : 'Task updated.');
      context.go(
        widget.original == null
            ? TaskNavigation.list(widget.mode)
            : TaskNavigation.detail(widget.mode, task.id),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = repositoryWriteMessage(
            error,
            context.tr(
              "Task could not be saved. Your changes are still here. Please try again.",
            ),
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
            Row(
              children: [
                IconButton(
                  onPressed: _saving ? null : _cancel,
                  tooltip: context.tr("Back"),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                Expanded(
                  child: Text(
                    context.tr(
                      widget.original == null ? "Add Task" : "Edit task",
                    ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                const LanguageMenu(),
                IconButton(
                  onPressed: _saving ? null : _save,
                  tooltip: context.tr(
                    widget.original == null ? "Create task" : "Save changes",
                  ),
                  icon: Icon(
                    Icons.check_rounded,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              context.tr(
                ref.watch(persistentTasksEnabledProvider)
                    ? "Saved to your private account"
                    : "Saved in memory until restart",
              ),
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              key: _titleKey,
              label: context.tr("Task title"),
              hintText: context.tr("What would you like to do?"),
              controller: _title,
              focusNode: _titleFocus,
              validator: (_) => _validation.errors[TaskEditorField.title],
              textInputAction: TextInputAction.next,
              maxLines: null,
              enabled: !_saving,
              onChanged: (_) => _changed(),
            ),
            const SizedBox(height: AppSpacing.lg),
            TaskDueDateField(
              key: _dueDateKey,
              isRequired: _repeat != null,
              controller: _dueDate,
              focusNode: _dueDateFocus,
              enabled: !_saving,
              onChanged: _changed,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (widget.mode == TaskMode.personal) ...[
              Text(
                context.tr("Repeat"),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final option in [null, ...RepeatFrequency.values])
                    ChoiceChip(
                      label: Text(
                        context.tr(option?.label ?? 'Does not repeat'),
                      ),
                      selected: _repeat == option,
                      onSelected: _saving
                          ? null
                          : (_) {
                              setState(() => _repeat = option);
                              if (_submitted) {
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (mounted) _form.currentState?.validate();
                                });
                              }
                            },
                    ),
                ],
              ),
              if (_repeat != null)
                Text(
                  _repeat == RepeatFrequency.daily
                      ? context.tr(
                          "The due date is the first day. Only the deadline repeats each day.",
                        )
                      : context.tr(
                          "The deadline repeats every week on the weekday of the first due date.",
                        ),
                ),
              const Divider(height: 32),
            ],
            AppIntervalFields(
              controllers: _interval,
              focusNodes: _intervalFocus,
              fieldKeys: _intervalKeys,
              validate: (field) => _validation.interval.errors[field],
              onChanged: _changed,
              enabled: !_saving,
            ),
            const Divider(height: 32),
            TaskAttributeFields(
              category: _category,
              effort: _effort,
              tags: _tags,
              onTagsChanged: (tags) {
                _tags = tags;
                _changed();
              },
              onChanged: _changed,
              enabled: !_saving,
              fieldKeys: _attributeKeys,
              focusNodes: _attributeFocus,
              validate: (field) => _validation.errors[field],
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              key: _notesKey,
              label: context.tr("Description (optional)"),
              helperText: context.tr("Add a little context or a next step."),
              controller: _notes,
              focusNode: _notesFocus,
              validator: (_) => _validation.errors[TaskEditorField.notes],
              maxLines: 4,
              enabled: !_saving,
              keyboardType: TextInputType.multiline,
              onChanged: (_) => _changed(),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (widget.mode == TaskMode.personal ||
                widget.original?.isAssignment == true) ...[
              TaskChecklistEditor(
                assignment: widget.original?.isAssignment == true,
                key: _checklistKey,
                items: _checklist,
                enabled: !_saving,
                onChanged: (items) {
                  _checklist = items;
                  _changed();
                },
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            Text(context.tr("Priority"), style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final priority in TaskPriority.values)
                  ChoiceChip(
                    label: Text(context.tr(priority.label), maxLines: 3),
                    selected: _priority == priority,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _priority = priority),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(context.tr("Status"), style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final status in TaskStatus.values)
                  ChoiceChip(
                    label: Text(context.tr(status.label), maxLines: 3),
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
              if (widget.original != null)
                TextButton(
                  onPressed: _saving
                      ? null
                      : () async {
                          final discard = await showAppConfirmationSheet(
                            context: context,
                            title: context.tr("Reload task?"),
                            message: context.tr(
                              "Discard this draft and load the latest saved task?",
                            ),
                            confirmLabel: context.tr("Reload task"),
                            cancelLabel: context.tr("Keep editing"),
                            destructive: true,
                          );
                          if (!discard || !context.mounted) return;
                          setState(() => _allowExit = true);
                          ref.invalidate(tasksProvider(widget.mode));
                          context.go(_returnPath);
                        },
                  child: Text(context.tr("Reload task")),
                ),
            ],
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: widget.original == null
                  ? context.tr("Create task")
                  : context.tr("Save changes"),
              onPressed: _save,
              isLoading: _saving,
              loadingLabel: context.tr("Saving task"),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: context.tr("Cancel"),
              variant: AppButtonVariant.text,
              onPressed: _saving ? null : _cancel,
            ),
          ],
        ),
      ),
    );
  }
}
