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
import '../application/routine_providers.dart';
import '../application/personal_today_provider.dart';

class RoutineEditorDialog extends ConsumerStatefulWidget {
  const RoutineEditorDialog({super.key, this.routine, required this.actions});
  final RoutineDocument? routine;
  final RoutineActions actions;

  @override
  ConsumerState<RoutineEditorDialog> createState() => _RoutineEditorState();
}

class _RoutineEditorState extends ConsumerState<RoutineEditorDialog> {
  final _form = GlobalKey<FormState>();
  final _banner = GlobalKey();
  late final _title = TextEditingController(text: widget.routine?.title);
  late RoutineType _type = widget.routine?.type ?? RoutineType.morning;
  late List<ChecklistItem> _items =
      widget.routine?.steps.items ??
      const [ChecklistItem(id: 'first', title: '')];
  late final _metadata =
      widget.routine?.metadata ?? widget.actions.repository.newMetadata();
  bool _busy = false;
  String? _error;

  bool get _dirty =>
      _title.text != (widget.routine?.title ?? '') ||
      _type != (widget.routine?.type ?? RoutineType.morning) ||
      (widget.routine?.steps != null
          ? !widget.routine!.steps.sameItems(_items)
          : _items.length != 1 || _items.first.title.isNotEmpty);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    if (_busy) return;
    if (_dirty) {
      final discard = await showAppConfirmationSheet(
        context: context,
        title: context.tr("Discard routine changes?"),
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
    final today = currentPersonalDay(ref);
    if (today == null) return;
    ref.invalidate(personalTodayProvider);
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      if (!identical(ref.read(routineActionsProvider), widget.actions)) return;
      final routine = RoutineDocument(
        metadata: _metadata,
        title: _title.text,
        type: _type,
        progressDate: today,
        steps: TaskChecklist([
          for (final item in _items)
            item.copyWith(
              isCompleted:
                  widget.routine?.progressDate == today &&
                  item.isCompleted &&
                  widget.routine!.steps.items.any(
                    (old) =>
                        old.id == item.id && old.title == item.title.trim(),
                  ),
            ),
        ]),
      );
      await widget.actions.save(routine, create: widget.routine == null);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = repositoryWriteMessage(
          error,
          context.tr("Could not save this routine. Try again."),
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
    RoutineActions? current;
    try {
      current = ref.watch(routineActionsProvider);
    } catch (_) {
      // A revoked login cannot reopen a draft under a different owner.
    }
    if (!identical(current, widget.actions)) {
      return AlertDialog(
        title: Text(context.tr("Your account changed")),
        content: Text(context.tr("Close this form and reopen Routines.")),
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
                    widget.routine == null
                        ? context.tr("Create routine")
                        : context.tr("Edit routine"),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    label: context.tr("Routine title"),
                    controller: _title,
                    enabled: !_busy,
                    textInputAction: TextInputAction.next,
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? context.tr("Enter a routine title.")
                        : validateTaskTitle(value),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.tr("Routine type"),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final type in RoutineType.values)
                        ChoiceChip(
                          label: Text(context.tr(type.label)),
                          selected: _type == type,
                          onSelected: _busy
                              ? null
                              : (_) => setState(() => _type = type),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TaskChecklistEditor.routine(
                    items: _items,
                    enabled: !_busy,
                    onChanged: (items) => setState(() => _items = items),
                  ),
                  const SizedBox(height: 16),
                  if (today == null)
                    Text(context.tr("Waiting for your profile time zone…")),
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
                        onPressed: _busy || today == null ? null : _save,
                        child: Text(
                          _busy
                              ? context.tr("Saving…")
                              : context.tr("Save routine"),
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
