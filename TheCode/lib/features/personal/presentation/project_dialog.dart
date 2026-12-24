import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/planner_background.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task.dart';
import '../application/project_providers.dart';

Future<bool?> showProjectDialog(
  BuildContext context,
  WidgetRef ref, {
  ProjectDocument? project,
  Task? task,
}) {
  final actions = ref.read(projectActionsProvider);
  if (task == null) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _ProjectDialog(actions: actions, project: project),
      ),
    );
  }
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _ProjectDialog(actions: actions, project: project, task: task),
  );
}

/// Project editing or a single task move. Keep the draft bound to the login that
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
  late final _description = TextEditingController(
    text: widget.project?.description,
  );
  late String _group = widget.project?.group ?? 'Work';
  late int _symbol = widget.project?.symbol ?? 0;
  late String? _start = widget.project?.startDate;
  late String? _end = widget.project?.endDate;
  static const groups = ['Work', 'Shopping', 'Study', 'Home', 'Family'];
  static const icons = [
    Icons.work_rounded,
    Icons.shopping_bag_rounded,
    Icons.menu_book_rounded,
    Icons.home_rounded,
    Icons.favorite_rounded,
  ];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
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
          ProjectDocument(
            metadata: _metadata,
            title: _title.text,
            group: _group,
            symbol: _symbol,
            startDate: _start,
            endDate: _end,
            description: _description.text,
          ),
          create: widget.project == null,
        );
      }
      if (mounted) Navigator.pop(context, true);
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
    if (task == null) return _editor(context, projects);
    final validChoice =
        (_selection != (task.projectId ?? '') &&
        (_selection.isEmpty ||
            projects?.any((p) => p.metadata.id == _selection) == true));
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(context.tr("Choose project")),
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
              else ...[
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
              ],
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
              _busy ? context.tr("Saving…") : context.tr("Save changes"),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pick(bool start) async {
    final current = start ? _start : _end;
    final first = !start && _start != null
        ? DateTime.parse(_start!)
        : DateTime(1);
    final initial = current == null ? DateTime.now() : DateTime.parse(current);
    final chosen = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: DateTime(9999, 12, 31),
    );
    if (!mounted || chosen == null) return;
    final day = chosen.toIso8601String().substring(0, 10);
    setState(() {
      if (start) {
        _start = day;
        if (_end != null && _end!.compareTo(day) < 0) _end = null;
      } else {
        _end = day;
      }
    });
  }

  Widget _editor(BuildContext context, List<ProjectDocument>? projects) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final name = context.tr(
      widget.project == null ? 'Add Project' : 'Edit Project',
    );
    Widget field(Widget child) => Container(
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(17),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0c463465),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(17),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
    InputDecoration decoration(String label) => InputDecoration(
      filled: false,
      labelText: context.tr(label),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      enabledBorder: InputBorder.none,
      focusedBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: c.primary, width: 2),
      ),
    );
    Widget dateTile(bool start) {
      final value = start ? _start : _end;
      final label = context.tr(start ? 'Start date' : 'End date');
      return field(
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          onTap: () => _pick(start),
          leading: const Icon(Icons.calendar_month_rounded),
          title: Text(
            label,
            style: theme.textTheme.bodySmall!.copyWith(
              color: c.onSurfaceVariant,
            ),
          ),
          subtitle: Text(
            value == null
                ? context.tr('Select date')
                : MaterialLocalizations.of(context)
                      .formatMediumDate(DateTime.parse(value)),
            style: theme.textTheme.bodyLarge,
          ),
          trailing: value == null
              ? Icon(Icons.arrow_drop_down_rounded, color: c.onSurface)
              : IconButton(
                  tooltip: context.tr('Clear'),
                  onPressed: () => setState(() {
                    if (start) {
                      _start = null;
                    } else {
                      _end = null;
                    }
                  }),
                  icon: const Icon(Icons.close_rounded),
                ),
        ),
      );
    }

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        body: PlannerBackground(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 18),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: _busy
                                ? null
                                : () => Navigator.pop(context),
                            tooltip: context.tr("Cancel"),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          Expanded(
                            child: Text(
                              name,
                              style: theme.textTheme.titleLarge,
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(width: 48),
                        ],
                      ),
                    ),
                    Expanded(
                      child: IgnorePointer(
                        ignoring: _busy,
                        child: Form(
                          key: _form,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                field(
                                  DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue: _group,
                                    decoration: decoration("Task Group")
                                        .copyWith(
                                          prefixIcon: Icon(
                                            icons[_symbol],
                                            color: const Color(0xffff65ae),
                                          ),
                                        ),
                                    items: [
                                      for (final group in {...groups, _group})
                                        DropdownMenuItem(
                                          value: group,
                                          child: Text(context.tr(group)),
                                        ),
                                    ],
                                    onChanged: (value) => setState(() {
                                      _group = value!;
                                      _symbol = groups
                                          .indexOf(_group)
                                          .clamp(0, 4);
                                    }),
                                  ),
                                ),
                                const SizedBox(height: 22),
                                field(
                                  TextFormField(
                                    controller: _title,
                                    decoration: decoration("Project name"),
                                    textInputAction: TextInputAction.next,
                                    validator: (value) {
                                      final title = (value ?? '').trim();
                                      if (title.isEmpty) {
                                        return context.tr(
                                          "Enter a project title.",
                                        );
                                      }
                                      if (title.length > 160) {
                                        return context.tr(
                                          "Use no more than 160 characters.",
                                        );
                                      }
                                      if (projects?.any(
                                            (p) =>
                                                p.metadata.id !=
                                                    widget
                                                        .project
                                                        ?.metadata
                                                        .id &&
                                                p.title.toLowerCase() ==
                                                    title.toLowerCase(),
                                          ) ==
                                          true) {
                                        return context.tr(
                                          "You already have a project with this title.",
                                        );
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                                const SizedBox(height: 22),
                                field(
                                  TextFormField(
                                    controller: _description,
                                    minLines: 4,
                                    maxLines: 8,
                                    decoration: decoration("Description")
                                        .copyWith(alignLabelWithHint: true),
                                    validator: (v) => context.validation(
                                      validateTaskNotes(v),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 22),
                                dateTile(true),
                                const SizedBox(height: 22),
                                dateTile(false),
                                const SizedBox(height: 22),
                                field(
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                      horizontal: 16,
                                    ),
                                    child: Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        CircleAvatar(
                                          backgroundColor: c.primaryContainer,
                                          child: Icon(
                                            icons[_symbol],
                                            color: c.primary,
                                          ),
                                        ),

                                        PopupMenuButton<int>(
                                          onSelected: (i) =>
                                              setState(() => _symbol = i),
                                          itemBuilder: (_) => [
                                            for (final (i, icon)
                                                in icons.indexed)
                                              PopupMenuItem(
                                                value: i,
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      icon,
                                                      color: c.primary,
                                                    ),
                                                    const SizedBox(width: 12),
                                                    Flexible(
                                                      child: Text(
                                                        context.tr(groups[i]),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                          ],
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: c.primaryContainer,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              context.tr("Change icon"),
                                              style: theme
                                                  .textTheme
                                                  .labelMedium!
                                                  .copyWith(color: c.primary),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_error != null)
                                  AppErrorBanner(message: _error!),
                                if (projects == null &&
                                    ref
                                        .watch(personalProjectsProvider)
                                        .hasError)
                                  TextButton(
                                    onPressed: () => ref.invalidate(
                                      personalProjectsProvider,
                                    ),
                                    child: Text(context.tr("Retry")),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                        ),
                        onPressed: _busy || projects == null
                            ? null
                            : () => _save(projects),
                        child: Text(
                          _busy
                              ? context.tr("Saving…")
                              : widget.project == null
                              ? name
                              : context.tr("Save changes"),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
