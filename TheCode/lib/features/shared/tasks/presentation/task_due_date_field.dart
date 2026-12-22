import 'package:flutter/material.dart';

import '../../../../core/widgets/app_text_field.dart';
import '../domain/task.dart';

/// Shared date-only editor with keyboard and calendar input.
class TaskDueDateField extends StatelessWidget {
  const TaskDueDateField({
    required this.controller,
    required this.onChanged,
    this.enabled = true,
    this.isRequired = false,
    this.focusNode,
    this.targetDate = false,
    this.today,
    super.key,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;
  final bool enabled;
  final bool isRequired;
  final bool targetDate;
  final DateTime? today;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppTextField(
        label: targetDate
            ? 'Target date'
            : isRequired
            ? 'Due date'
            : 'Due date (optional)',
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        helperText: isRequired
            ? 'Use YYYY-MM-DD. Past dates are allowed.'
            : 'Use YYYY-MM-DD, or leave blank. Past dates are allowed.',
        validator: (value) => isRequired && (value?.trim().isEmpty ?? true)
            ? targetDate
                  ? 'Enter a target date.'
                  : 'Enter a due date.'
            : validateTaskDueDate(value?.trim()),
        onChanged: (_) => onChanged(),
        textInputAction: TextInputAction.next,
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(targetDate ? 'Choose target date' : 'Choose due date'),
          onPressed: !enabled
              ? null
              : () async {
                  final value = controller.text.trim();
                  final selected = await showDatePicker(
                    context: context,
                    initialDate:
                        value.isNotEmpty && validateTaskDueDate(value) == null
                        ? DateTime.parse(value)
                        : today ?? DateTime.now(),
                    currentDate: today,
                    firstDate: DateTime(1),
                    lastDate: DateTime(9999, 12, 31),
                  );
                  if (selected == null || !context.mounted) return;
                  controller.text = selected.toIso8601String().substring(0, 10);
                  onChanged();
                },
        ),
      ),
    ],
  );
}

String taskDueLabel(Task task) {
  if (task.repeat case final rule?) {
    return 'Due ${task.dueDate} · ${rule.frequency.label}';
  }
  if (task.dueDate != null) return 'Due ${task.dueDate}';
  if (task.dueAt != null) {
    return 'Due ${task.dueAt!.toLocal().toString().substring(0, 16)}';
  }
  return 'No due date';
}
