import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../../core/widgets/app_confirmation_sheet.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/repository_error.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_due_date_field.dart';
import '../../shared/tasks/presentation/task_checklist_editor.dart';
import '../../shared/tasks/presentation/task_page.dart';
import '../domain/assignment_draft.dart';

class AssignmentEditorScreen extends ConsumerWidget {
  const AssignmentEditorScreen({this.courseId, super.key});
  final String? courseId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(persistentTasksEnabledProvider)) {
      return TaskPage(
        child: AppEmptyState(
          title: context.tr("Assignments need a signed-in workspace"),
          message: context.tr(
            "Course-linked assignments are available in the Firebase Campus workspace.",
          ),
        ),
      );
    }
    try {
      final owner = ref.watch(planningRepositoriesProvider).tasks.ownerId;
      return TaskPage(
        child: _AssignmentEditor(
          key: ValueKey((owner, courseId)),
          ownerId: owner,
          initialCourseId: courseId,
        ),
      );
    } catch (error) {
      return TaskPage(
        child: RepositoryError(
          error: error,
          fallback: context.tr("Assignments could not be loaded."),
          onRetry: () => ref.invalidate(planningRepositoriesProvider),
        ),
      );
    }
  }
}

class _AssignmentEditor extends ConsumerStatefulWidget {
  const _AssignmentEditor({
    required this.ownerId,
    this.initialCourseId,
    super.key,
  });
  final String ownerId;
  final String? initialCourseId;
  @override
  ConsumerState<_AssignmentEditor> createState() => _AssignmentEditorState();
}

class _AssignmentEditorState extends ConsumerState<_AssignmentEditor> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(),
      _notes = TextEditingController(),
      _due = TextEditingController();
  late String? _courseId = widget.initialCourseId;
  TaskStatus _status = TaskStatus.toDo;
  TaskPriority _priority = TaskPriority.normal;
  List<ChecklistItem> _subtasks = [];
  DocumentMetadata? _metadata;
  TaskDocument? _submitted;
  Object? _error;
  bool _busy = false,
      _uncertain = false,
      _confirming = false,
      _allowExit = false;
  bool get _dirty =>
      _title.text.isNotEmpty ||
      _notes.text.isNotEmpty ||
      _subtasks.isNotEmpty ||
      _due.text.isNotEmpty ||
      _courseId != widget.initialCourseId ||
      _status != TaskStatus.toDo ||
      _priority != TaskPriority.normal;
  String get _returnPath => widget.initialCourseId == null
      ? '/campus/tasks'
      : '/campus/courses/${Uri.encodeComponent(widget.initialCourseId!)}';
  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _due.dispose();
    super.dispose();
  }

  Future<void> _cancel({String? destination}) async {
    if (_busy || _confirming) return;
    _confirming = true;
    final discard =
        !_dirty ||
        await showAppConfirmationSheet(
          context: context,
          title: context.tr("Discard assignment?"),
          message: context.tr("Your unsaved assignment changes will be lost."),
          confirmLabel: context.tr("Discard changes"),
          cancelLabel: context.tr("Keep editing"),
          destructive: true,
        );
    _confirming = false;
    if (mounted && discard) {
      setState(() => _allowExit = true);
      context.go(destination ?? _returnPath);
    }
  }

  void _complete(TaskDocument document, {bool reconciled = false}) {
    if (reconciled) {
      ref.read(planningRevisionProvider(TaskMode.campus).notifier).changed();
      ref.invalidate(planningTasks.list(TaskMode.campus));
      ref.invalidate(
        planningTasks.item((TaskMode.campus, document.metadata.id)),
      );
    }
    setState(() => _allowExit = true);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.tr("Assignment created."))));
    context.go('/campus/courses/${Uri.encodeComponent(document.courseId!)}');
  }

  Future<void> _save(CourseDocument? course) async {
    if (_busy ||
        _uncertain ||
        !_form.currentState!.validate() ||
        course == null) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = ref.read(planningTasks.repository);
      if (repository.ownerId != widget.ownerId) {
        throw const RepositoryFailure(FailureKind.unauthenticated);
      }
      _metadata ??= repository.newMetadata();
      _submitted = AssignmentDraft(
        subtasks: TaskChecklist(_subtasks),
        title: _title.text,
        notes: _notes.text,
        dueDate: _due.text,
        status: _status,
        priority: _priority,
      ).document(_metadata!, course);
      final receipt = await ref
          .read(planningTasks.mutations(TaskMode.campus).notifier)
          .create(_submitted!);
      if (!mounted) return;
      if (receipt != null) {
        _complete(_submitted!);
        return;
      }
      _error = ref.read(planningTasks.mutations(TaskMode.campus)).error;
      _uncertain =
          _error != null && repositoryFailure(_error!).writeMayHaveCommitted;
    } catch (error) {
      if (mounted) _error = error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkSaved() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = ref.read(planningTasks.repository);
      final saved = await repository.fetch(_metadata!.id, TaskMode.campus);
      if (!mounted ||
          !identical(repository, ref.read(planningTasks.repository))) {
        return;
      }
      if (saved == null) {
        setState(() => _uncertain = false);
      } else if (sameAssignment(saved, _submitted!)) {
        _complete(saved, reconciled: true);
      } else {
        setState(() => _error = const RepositoryFailure(FailureKind.conflict));
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(planningTasks.mutations(TaskMode.campus));
    final state = ref.watch(courses.list(TaskMode.campus));
    final active =
        (state.asData?.value ?? <CourseDocument>[])
            .where((c) => c.metadata.ownerId == widget.ownerId && !c.archived)
            .toList()
          ..sort((a, b) {
            final order = '${a.code} ${a.term}'.compareTo(
              '${b.code} ${b.term}',
            );
            return order == 0 ? a.metadata.id.compareTo(b.metadata.id) : order;
          });
    final selected = active
        .where((c) => c.metadata.id == _courseId)
        .firstOrNull;
    final enabled = !_busy && !_uncertain;
    return PopScope(
      canPop: _allowExit || (!_dirty && !_busy),
      onPopInvokedWithResult: (didPop, _) {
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
                onPressed: _busy ? null : _cancel,
                icon: const Icon(Icons.arrow_back),
                label: Text(context.tr("Cancel")),
              ),
            ),
            Semantics(
              header: true,
              child: Text(
                context.tr("Create assignment"),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            Text(context.tr("Campus · Saved to your private account")),
            const SizedBox(height: 16),
            RepositoryStateView(
              state: state,
              loadingLabel: context.tr("Loading your courses"),
              errorMessage: context.tr("Courses could not be loaded."),
              onRetry: () => ref.invalidate(courses.list(TaskMode.campus)),
              builder: (_) => active.isEmpty
                  ? AppEmptyState(
                      title: context.tr("No active courses"),
                      message: context.tr(
                        "Create a course before adding an assignment.",
                      ),
                      actionLabel: context.tr("Go to courses"),
                      onAction: _busy
                          ? null
                          : () => _cancel(destination: '/campus/courses'),
                    )
                  : DropdownButtonFormField<String>(
                      key: ValueKey((
                        'assignment-course',
                        selected?.metadata.id,
                        active.map((c) => c.metadata.id).join(','),
                      )),
                      initialValue: selected?.metadata.id,
                      isExpanded: true,
                      itemHeight: null,
                      decoration: InputDecoration(
                        labelText: context.tr("Course"),
                      ),
                      items: [
                        for (final course in active)
                          DropdownMenuItem(
                            value: course.metadata.id,
                            child: Text(
                              '${course.code} · ${course.title} (${course.term})',
                            ),
                          ),
                      ],
                      onChanged: enabled
                          ? (value) => setState(() => _courseId = value)
                          : null,
                      validator: (value) => value == null
                          ? context.tr("Choose an active course.")
                          : null,
                    ),
            ),
            if (_courseId != null && state.asData != null && selected == null)
              Text(
                context.tr(
                  "The selected course is no longer available. Choose an active course.",
                ),
              ),
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey('assignment-title'),
              controller: _title,
              enabled: enabled,
              maxLines: null,
              decoration: InputDecoration(
                labelText: context.tr("Assignment title"),
              ),
              validator: (v) => context.validation(validateTaskTitle(v)),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            TaskDueDateField(
              key: const ValueKey('assignment-due'),
              controller: _due,
              isRequired: true,
              enabled: enabled,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<TaskStatus>(
              key: const ValueKey('assignment-status'),
              initialValue: _status,
              isExpanded: true,
              itemHeight: null,
              decoration: InputDecoration(labelText: context.tr("Status")),
              items: [
                for (final value in TaskStatus.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(context.tr(value.label)),
                  ),
              ],
              onChanged: enabled
                  ? (value) => setState(() => _status = value!)
                  : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<TaskPriority>(
              key: const ValueKey('assignment-priority'),
              initialValue: _priority,
              isExpanded: true,
              itemHeight: null,
              decoration: InputDecoration(labelText: context.tr("Priority")),
              items: [
                for (final value in TaskPriority.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(context.tr(value.label)),
                  ),
              ],
              onChanged: enabled
                  ? (value) => setState(() => _priority = value!)
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey('assignment-notes'),
              controller: _notes,
              enabled: enabled,
              minLines: 2,
              maxLines: null,
              decoration: InputDecoration(
                labelText: context.tr("Notes (optional)"),
              ),
              validator: (v) => context.validation(validateTaskNotes(v)),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            TaskChecklistEditor(
              assignment: true,
              items: _subtasks,
              enabled: enabled,
              onChanged: (items) => setState(() => _subtasks = items),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              AppErrorBanner(
                message: repositoryWriteMessage(
                  _error!,
                  context.tr(
                    "Assignment could not be saved. Your draft is still here.",
                  ),
                ),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => ref.invalidate(courses.list(TaskMode.campus)),
                child: Text(context.tr("Refresh courses")),
              ),
            ],
            if (_uncertain)
              TextButton(
                onPressed: _busy ? null : _checkSaved,
                child: Text(context.tr("Check saved assignment")),
              ),
            FilledButton(
              onPressed: enabled && state.asData != null && active.isNotEmpty
                  ? () => _save(selected)
                  : null,
              child: Text(
                _busy ? context.tr("Saving…") : context.tr("Create assignment"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
