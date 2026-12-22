import 'dart:math';

import 'package:flutter/material.dart';

import '../domain/task.dart';

/// Steps remain local to the parent form until Save.
class TaskChecklistEditor extends StatelessWidget {
  const TaskChecklistEditor({
    required this.items,
    required this.onChanged,
    required this.enabled,
    bool assignment = false,
    super.key,
  }) : _item = assignment ? 'Subtask' : 'Checklist item';

  const TaskChecklistEditor.milestones({
    required this.items,
    required this.onChanged,
    required this.enabled,
    super.key,
  }) : _item = 'Milestone';

  const TaskChecklistEditor.routine({
    required this.items,
    required this.onChanged,
    required this.enabled,
    super.key,
  }) : _item = 'Step';
  final List<ChecklistItem> items;
  final ValueChanged<List<ChecklistItem>> onChanged;
  final bool enabled;
  final String _item;
  bool get _checklist => _item == 'Checklist item';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        _checklist ? 'Checklist' : '${_item}s',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      Text(
        _item == 'Step'
            ? 'Add 1 to ${TaskChecklist.maxItems} steps in order. Check them off after saving.'
            : !_checklist
            ? 'Add up to ${TaskChecklist.maxItems} ${_item.toLowerCase()}s. Check them off separately after saving.'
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
                  labelText: '$_item ${index + 1}',
                  errorMaxLines: 4,
                ),
                validator: (value) =>
                    !_checklist && (value ?? '').trim().isEmpty
                    ? 'Enter a ${_item.toLowerCase()} title.'
                    : validateChecklistTitle(value),
                onChanged: (title) => onChanged([
                  for (var i = 0; i < items.length; i++)
                    i == index ? items[i].copyWith(title: title) : items[i],
                ]),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: enabled && (_item != 'Step' || items.length > 1)
                      ? () => onChanged([...items]..removeAt(index))
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                  label: Text(
                    'Remove ${_checklist ? 'item' : _item.toLowerCase()} ${index + 1}',
                  ),
                ),
              ),
            ],
          ),
        ),
      if (items.isEmpty && _checklist) const Text('No checklist items yet.'),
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
          label: Text('Add ${_item.toLowerCase()}'),
        ),
      ),
    ],
  );
}
