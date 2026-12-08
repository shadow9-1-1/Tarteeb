String? validateTaskCategory(String? value) =>
    (value ?? '').trim().length > 80 ? 'Use no more than 80 characters.' : null;

String? validateTaskTags(List<String> values) {
  if (values.length > 10) return 'Use no more than 10 tags.';
  final tags = values.map((tag) => tag.trim()).toList();
  if (tags.any((tag) => tag.isEmpty)) {
    return 'Enter a tag or remove the empty tag.';
  }
  if (tags.any((tag) => tag.length > 32)) {
    return 'Use no more than 32 characters per tag.';
  }
  if (tags.toSet().length != tags.length) return 'Each tag must be unique.';
  return null;
}

String? validateEstimatedMinutes(String value) {
  final text = value.trim();
  if (text.isEmpty) return null;
  final minutes = int.tryParse(text);
  return !RegExp(r'^\d+$').hasMatch(text) ||
          minutes == null ||
          minutes < 1 ||
          minutes > 1440
      ? 'Enter a whole number from 1 to 1440 minutes.'
      : null;
}

/// Validated, immutable optional task attributes. Empty values clear attributes;
/// effort is an estimate independent of the scheduled interval's duration.
final class TaskAttributes {
  factory TaskAttributes({
    String? category,
    List<String> tags = const [],
    int? estimatedMinutes,
  }) {
    final error =
        validateTaskCategory(category) ??
        validateTaskTags(tags) ??
        validateEstimatedMinutes(estimatedMinutes?.toString() ?? '');
    if (error != null) throw FormatException(error);
    final normalized = category?.trim();
    return TaskAttributes._(
      normalized == null || normalized.isEmpty ? null : normalized,
      List.unmodifiable(tags.map((tag) => tag.trim())),
      estimatedMinutes,
    );
  }
  const TaskAttributes.empty()
    : category = null,
      tags = const [],
      estimatedMinutes = null;
  const TaskAttributes._(this.category, this.tags, this.estimatedMinutes);
  final String? category;
  final List<String> tags;
  final int? estimatedMinutes;
}
