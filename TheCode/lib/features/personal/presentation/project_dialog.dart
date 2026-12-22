import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task.dart';
import '../application/project_providers.dart';

Future<void> showProjectDialog(
  BuildContext context,
  WidgetRef ref, {
  ProjectDocument? project,
  Task? task,
}) {
  final actions = ref.read(projectActionsProvider);
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _ProjectDialog(actions: actions, project: project, task: task),
  );
}

/// A name edit or a single task move. Keep the draft bound to the login that
/// opened the dialog, including while a write is in flight.
class _ProjectDialog extends ConsumerStatefulWidget {
  const _ProjectDialog({required this.actions, this.project, this.task});
  final ProjectActions actions;
  final ProjectDocument? project;
  final Task? task;

  @override
  ConsumerState<_ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends ConsumerState<_ProjectDialog> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.project?.title);
  late final _metadata =
      widget.project?.metadata ?? widget.actions.projects.newMetadata();
  late String _selection = widget.task?.projectId ?? '';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save(List<ProjectDocument> projects) async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!identical(widget.actions, ref.read(projectActionsProvider))) return;
      if (widget.task case final task?) {
        final target = _selection.isEmpty
            ? null
            : projects.singleWhere((p) => p.metadata.id == _selection);
        await widget.actions.move(task, target);
      } else {
        await widget.actions.save(
          ProjectDocument(metadata: _metadata, title: _title.text),
          create: widget.project == null,
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = repositoryWriteMessage(
          error,
          context.tr("Could not save changes. Try again."),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ProjectActions? current;
    try {
      current = ref.watch(projectActionsProvider);
    } catch (_) {
      // Revoked accounts cannot continue the old draft.
    }
    if (!identical(current, widget.actions)) {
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
    final task = widget.task;
    final projects = ref.watch(personalProjectsProvider).asData?.value;
    final validChoice =
        task == null ||
        (_selection != (task.projectId ?? '') &&
            (_selection.isEmpty ||
                projects?.any((p) => p.metadata.id == _selection) == true));
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          task != null
              ? context.tr("Choose project")
              : widget.project == null
              ? context.tr("New project")
              : context.tr("Rename project"),
        ),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (projects == null && !_busy)
                Text(
                  context.tr(
                    "Projects unavailable. Close and refresh projects.",
                  ),
                )
              else if (task != null) ...[
                Text(
                  task.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                RadioGroup<String>(
                  groupValue: _selection,
                  onChanged: (value) => setState(() {
                    _selection = value!;
                    _error = null;
                  }),
                  child: Column(
                    children: [
                      RadioListTile<String>(
                        enabled: !_busy,
                        contentPadding: EdgeInsets.zero,
                        value: '',
                        title: Text(context.tr("No project")),
                      ),
                      for (final project
                          in projects ?? const <ProjectDocument>[])
                        RadioListTile<String>(
                          enabled: !_busy,
                          contentPadding: EdgeInsets.zero,
                          value: project.metadata.id,
                          title: Text(project.title),
                        ),
                    ],
                  ),
                ),
              ] else
                AppTextField(
                  label: context.tr("Project title"),
                  controller: _title,
                  enabled: !_busy,
                  validator: (value) {
                    final title = (value ?? '').trim();
                    if (title.isEmpty) {
                      return context.tr("Enter a project title.");
                    }
                    if (title.length > 160) {
                      return context.tr("Use no more than 160 characters.");
                    }
                    if (projects?.any(
                          (p) =>
                              p.metadata.id != widget.project?.metadata.id &&
                              p.title.toLowerCase() == title.toLowerCase(),
                        ) ==
                        true) {
                      return context.tr(
                        "You already have a project with this title.",
                      );
                    }
                    return null;
                  },
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
              if (_error != null) AppErrorBanner(message: _error!),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(context.tr("Cancel")),
          ),
          FilledButton(
            onPressed: _busy || projects == null || !validChoice
                ? null
                : () => _save(projects),
            child: Text(
              _busy
                  ? context.tr("Saving…")
                  : task == null
                  ? context.tr("Save project")
                  : context.tr("Save changes"),
            ),
          ),
        ],
      ),
    );
  }
}
