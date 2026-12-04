import 'dart:math';

import 'package:flutter/material.dart';

import '../domain/task.dart';

/// Embedded only in the Personal task form. Drafts remain local until Save.
class TaskChecklistEditor extends StatelessWidget {
  const TaskChecklistEditor({
    required this.items,
    required this.onChanged,
    required this.enabled,
    super.key,
  });
  final List<ChecklistItem> items;
  final ValueChanged<List<ChecklistItem>> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Checklist', style: Theme.of(context).textTheme.titleMedium),
      const Text(
        'Add up to 8 steps. Checking steps does not change the task status.',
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
                  labelText: 'Checklist item ${index + 1}',
                ),
                validator: validateChecklistTitle,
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
                  label: Text('Remove item ${index + 1}'),
                ),
              ),
            ],
          ),
        ),
      if (items.isEmpty) const Text('No checklist items yet.'),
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
          label: const Text('Add checklist item'),
        ),
      ),
    ],
  );
}
