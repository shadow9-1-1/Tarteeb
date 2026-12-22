import 'dart:math';

import 'package:flutter/material.dart';

import '../domain/task.dart';

/// Assignment subtasks and Personal checklist drafts remain local until Save.
class TaskChecklistEditor extends StatelessWidget {
  const TaskChecklistEditor({
    required this.items,
    required this.onChanged,
    required this.enabled,
    this.assignment = false,
    super.key,
  });
  final List<ChecklistItem> items;
  final ValueChanged<List<ChecklistItem>> onChanged;
  final bool enabled;
  final bool assignment;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        assignment ? 'Subtasks' : 'Checklist',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      Text(
        assignment
            ? 'Add up to ${TaskChecklist.maxItems} subtasks. Check them off separately after saving.'
            : 'Add up to 8 steps. Checking steps does not change the task status.',
      ),
      for (var index = 0; index < items.length; index++)
        Padding(
          key: ValueKey('checklist-editor-${items[index].id}'),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: ValueKey('checklist-title-${items[index].id}'),
                initialValue: items[index].title,
                enabled: enabled,
                maxLines: null,
                decoration: InputDecoration(
                  labelText: assignment
                      ? 'Subtask ${index + 1}'
                      : 'Checklist item ${index + 1}',
                ),
                validator: (value) => assignment && (value ?? '').trim().isEmpty
                    ? 'Enter a subtask title.'
                    : validateChecklistTitle(value),
                onChanged: (title) => onChanged([
                  for (var i = 0; i < items.length; i++)
                    i == index ? items[i].copyWith(title: title) : items[i],
                ]),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: enabled
                      ? () => onChanged([...items]..removeAt(index))
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                  label: Text(
                    assignment
                        ? 'Remove subtask ${index + 1}'
                        : 'Remove item ${index + 1}',
                  ),
                ),
              ),
            ],
          ),
        ),
      if (items.isEmpty && !assignment) const Text('No checklist items yet.'),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          onPressed: enabled && items.length < TaskChecklist.maxItems
              ? () {
                  final random = Random.secure();
                  final id = List.generate(
                    16,
                    (_) =>
                        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
                  ).join();
                  onChanged([...items, ChecklistItem(id: id, title: '')]);
                }
              : null,
          icon: const Icon(Icons.add),
          label: Text(assignment ? 'Add subtask' : 'Add checklist item'),
        ),
      ),
    ],
  );
}
