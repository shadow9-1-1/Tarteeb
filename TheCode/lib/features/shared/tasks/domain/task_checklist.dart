/// Shared step format for Personal checklists and Campus assignment subtasks.
/// Item identity survives edits, reordering and completion.
class ChecklistItem {
  const ChecklistItem({
    required this.id,
    required this.title,
    this.isCompleted = false,
  });
  final String id, title;
  final bool isCompleted;

  ChecklistItem copyWith({String? title, bool? isCompleted}) => ChecklistItem(
    id: id,
    title: title ?? this.title,
    isCompleted: isCompleted ?? this.isCompleted,
  );
}

String? validateChecklistTitle(String? value) =>
    value == null || value.trim().isEmpty
    ? 'Enter a checklist item.'
    : value.trim().length > 160
    ? 'Use no more than 160 characters.'
    : null;

class TaskChecklist {
  const TaskChecklist.empty() : items = const [];
  factory TaskChecklist(Iterable<ChecklistItem> items) {
    final copy = items
        .map((item) => item.copyWith(title: item.title.trim()))
        .toList();
    final error = validateItems(copy);
    if (error != null) throw FormatException(error);
    return TaskChecklist._(List.unmodifiable(copy));
  }
  const TaskChecklist._(this.items);
  static const maxItems = 8;
  final List<ChecklistItem> items;
  int get completed => items.where((item) => item.isCompleted).length;
  String get progressLabel =>
      '$completed of ${items.length} checklist items complete';
  String get subtaskProgress =>
      '$completed of ${items.length} ${items.length == 1 ? 'subtask' : 'subtasks'} complete';

  static String? validateItems(Iterable<ChecklistItem> items) {
    if (items.length > maxItems) return 'Use no more than 8 checklist items.';
    final ids = <String>{};
    for (final item in items) {
      if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(item.id) ||
          !ids.add(item.id)) {
        return 'Checklist items must have unique valid IDs.';
      }
      final error = validateChecklistTitle(item.title);
      if (error != null) return error;
    }
    return null;
  }

  factory TaskChecklist.fromFields(Object? value) {
    if (value is! Map ||
        value.length != 2 ||
        value['order'] is! List ||
        value['items'] is! Map) {
      throw const FormatException('Invalid checklist.');
    }
    final order = value['order'] as List;
    final records = value['items'] as Map;
    if (order.length != records.length ||
        order.toSet().length != order.length) {
      throw const FormatException('Invalid checklist order.');
    }
    return TaskChecklist(
      order.map((id) {
        final item = records[id];
        if (id is! String ||
            item is! Map ||
            item.length != 2 ||
            item['title'] is! String ||
            item['completed'] is! bool) {
          throw const FormatException('Invalid checklist item.');
        }
        return ChecklistItem(
          id: id,
          title: item['title'] as String,
          isCompleted: item['completed'] as bool,
        );
      }),
    );
  }
  Map<String, Object> toFields() => Map.unmodifiable({
    'order': List<String>.unmodifiable(items.map((item) => item.id)),
    'items': Map<String, Object>.unmodifiable({
      for (final item in items)
        item.id: Map<String, Object>.unmodifiable({
          'title': item.title,
          'completed': item.isCompleted,
        }),
    }),
  });
  bool sameItems(Iterable<ChecklistItem> other) {
    final values = other.toList();
    if (items.length != values.length) return false;
    for (var i = 0; i < items.length; i++) {
      if (items[i].id != values[i].id ||
          items[i].title != values[i].title ||
          items[i].isCompleted != values[i].isCompleted) {
        return false;
      }
    }
    return true;
  }
}
