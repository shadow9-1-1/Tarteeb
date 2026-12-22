import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../application/task_editor_view_model.dart';

/// Shared Campus/Personal fields. Tags are separate inputs so punctuation and
/// spaces remain part of a tag. Drafts never write until the enclosing form saves.
class TaskAttributeFields extends StatefulWidget {
  const TaskAttributeFields({
    required this.category,
    required this.effort,
    required this.tags,
    required this.onTagsChanged,
    required this.onChanged,
    required this.enabled,
    required this.fieldKeys,
    required this.focusNodes,
    required this.validate,
    super.key,
  });
  final TextEditingController category, effort;
  final List<String> tags;
  final ValueChanged<List<String>> onTagsChanged;
  final VoidCallback onChanged;
  final bool enabled;
  final Map<TaskEditorField, GlobalKey> fieldKeys;
  final Map<TaskEditorField, FocusNode> focusNodes;
  final String? Function(TaskEditorField) validate;

  @override
  State<TaskAttributeFields> createState() => _TaskAttributeFieldsState();
}

class _TaskAttributeFieldsState extends State<TaskAttributeFields> {
  late final List<int> _tagIds;
  late int _nextTagId;

  @override
  void initState() {
    super.initState();
    _tagIds = List.generate(widget.tags.length, (index) => index);
    _nextTagId = widget.tags.length;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppTextField(
        key: widget.fieldKeys[TaskEditorField.category],
        label: context.tr("Category (optional)"),
        controller: widget.category,
        focusNode: widget.focusNodes[TaskEditorField.category],
        validator: (_) => widget.validate(TaskEditorField.category),
        enabled: widget.enabled,
        maxLines: null,
        onChanged: (_) => widget.onChanged(),
      ),
      const SizedBox(height: AppSpacing.lg),
      FormField<List<String>>(
        key: widget.fieldKeys[TaskEditorField.tags],
        validator: (_) => widget.validate(TaskEditorField.tags),
        builder: (field) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr("Tags (optional)"),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(context.tr("Up to 10 unique tags, 32 characters each.")),
            for (var index = 0; index < widget.tags.length; index++)
              Column(
                key: ValueKey(_tagIds[index]),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    label: context.tr("Tag {0}", [index + 1]),
                    initialValue: widget.tags[index],
                    enabled: widget.enabled,
                    maxLines: null,
                    onChanged: (value) => widget.onTagsChanged([
                      for (var i = 0; i < widget.tags.length; i++)
                        i == index ? value : widget.tags[i],
                    ]),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: !widget.enabled
                          ? null
                          : () {
                              _tagIds.removeAt(index);
                              widget.onTagsChanged(
                                [...widget.tags]..removeAt(index),
                              );
                            },
                      icon: const Icon(Icons.remove_circle_outline),
                      label: Text(context.tr("Remove tag {0}", [index + 1])),
                    ),
                  ),
                ],
              ),
            if (field.errorText != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  context.feedback(field.errorText!),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: !widget.enabled || widget.tags.length >= 10
                    ? null
                    : () {
                        _tagIds.add(_nextTagId++);
                        widget.onTagsChanged([...widget.tags, '']);
                      },
                icon: const Icon(Icons.add),
                label: Text(context.tr("Add tag")),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      AppTextField(
        key: widget.fieldKeys[TaskEditorField.estimatedMinutes],
        label: context.tr("Estimated effort (minutes, optional)"),
        helperText: context.tr(
          "1–1440 minutes. This estimate does not change your start/end times.",
        ),
        controller: widget.effort,
        focusNode: widget.focusNodes[TaskEditorField.estimatedMinutes],
        validator: (_) => widget.validate(TaskEditorField.estimatedMinutes),
        keyboardType: TextInputType.number,
        enabled: widget.enabled,
        onChanged: (_) => widget.onChanged(),
      ),
    ],
  );
}
