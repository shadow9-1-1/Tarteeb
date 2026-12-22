import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_confirmation_sheet.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/presentation/task_checklist_editor.dart';
import '../../shared/tasks/presentation/task_due_date_field.dart';
import '../application/goal_providers.dart';
import '../application/personal_today_provider.dart';
import '../domain/personal_goal.dart';
import 'goal_progress_view.dart';

class GoalEditorDialog extends ConsumerStatefulWidget {
  const GoalEditorDialog({super.key, this.goal, required this.actions});
  final GoalDocument? goal;
  final GoalActions actions;

  @override
  ConsumerState<GoalEditorDialog> createState() => _GoalEditorState();
}

class _GoalEditorState extends ConsumerState<GoalEditorDialog> {
  final _form = GlobalKey<FormState>();
  final _banner = GlobalKey();
  late final _title = TextEditingController(text: widget.goal?.title);
  late final _description = TextEditingController(
    text: widget.goal?.description,
  );
  late final _date = TextEditingController(text: widget.goal?.targetDate);
  late final _initial = widget.goal?.milestones ?? const TaskChecklist.empty();
  late List<ChecklistItem> _items = _initial.items;
  late final _metadata =
      widget.goal?.metadata ?? widget.actions.repository.newMetadata();
  bool _busy = false;
  String? _error;

  bool get _dirty =>
      _title.text != (widget.goal?.title ?? '') ||
      _description.text != (widget.goal?.description ?? '') ||
      _date.text != (widget.goal?.targetDate ?? '') ||
      !_initial.sameItems(_items);

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _date.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    if (_busy) return;
    if (_dirty) {
      final discard = await showAppConfirmationSheet(
        context: context,
        title: context.tr("Discard goal changes?"),
        message: context.tr("Your unsaved changes will be lost."),
        confirmLabel: context.tr("Discard changes"),
        cancelLabel: context.tr("Keep editing"),
        destructive: true,
      );
      if (!mounted || !discard) return;
    }
    Navigator.of(context).pop();
  }

  void _reveal(BuildContext? target) {
    if (target == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (target.mounted) Scrollable.ensureVisible(target, alignment: 0.2);
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      _reveal(invalid.first.context);
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      if (!identical(ref.read(goalActionsProvider), widget.actions)) return;
      final goal = GoalDocument(
        metadata: _metadata,
        title: _title.text,
        description: _description.text,
        targetDate: _date.text.trim(),
        milestones: TaskChecklist(_items),
      );
      await widget.actions.save(goal, create: widget.goal == null);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = repositoryWriteMessage(
          error,
          context.tr("Could not save this goal. Try again."),
        );
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _banner.currentContext != null) {
          Scrollable.ensureVisible(_banner.currentContext!);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    GoalActions? current;
    try {
      current = ref.watch(goalActionsProvider);
    } catch (_) {
      // A revoked login cannot reopen a draft under a different owner.
    }
    if (!identical(current, widget.actions)) {
      return AlertDialog(
        title: Text(context.tr("Your account changed")),
        content: Text(context.tr("Close this form and reopen Goals.")),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr("Close")),
          ),
        ],
      );
    }
    final today = ref.watch(personalTodayProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.goal == null
                        ? context.tr("Create goal")
                        : context.tr("Edit goal"),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    label: context.tr("Goal title"),
                    controller: _title,
                    enabled: !_busy,
                    textInputAction: TextInputAction.next,
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? context.tr("Enter a goal title.")
                        : validateTaskTitle(value),
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: context.tr("Description"),
                    controller: _description,
                    enabled: !_busy,
                    maxLines: 3,
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? context.tr("Enter a description.")
                        : validateTaskNotes(value),
                  ),
                  const SizedBox(height: 12),
                  TaskDueDateField(
                    controller: _date,
                    today: today == null ? null : DateTime.parse(today),
                    enabled: !_busy,
                    isRequired: true,
                    targetDate: true,
                    onChanged: () {},
                  ),
                  const SizedBox(height: 12),
                  TaskChecklistEditor.milestones(
                    items: _items,
                    enabled: !_busy,
                    onChanged: (items) => setState(() => _items = items),
                  ),
                  if (widget.goal != null &&
                      !_initial.sameItems(_items) &&
                      TaskChecklist.validateItems(_items) == null) ...[
                    const SizedBox(height: 12),
                    GoalProgressView(
                      GoalProgress(TaskChecklist(_items)),
                      preview: true,
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (_error != null)
                    AppErrorBanner(key: _banner, message: _error!),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: _busy ? null : _cancel,
                        child: Text(context.tr("Cancel")),
                      ),
                      FilledButton(
                        onPressed: _busy ? null : _save,
                        child: Text(
                          _busy
                              ? context.tr("Saving…")
                              : context.tr("Save goal"),
                        ),
                      ),
                    ],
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
