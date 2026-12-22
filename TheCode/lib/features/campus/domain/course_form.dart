import '../../shared/planning/domain/planning_document.dart';

enum CourseField { code, title, term, instructor, color, credits }

/// Input validation mirrors the persisted course schema. IDs are allocated once
/// by the owner-bound repository, never derived from an editable course code.
class CourseForm {
  CourseForm(this.values);
  final Map<CourseField, String> values;
  String value(CourseField field) => (values[field] ?? '').trim();

  String? error(CourseField field) {
    final text = value(field);
    final max = switch (field) {
      CourseField.code => 24,
      CourseField.title => 160,
      CourseField.term => 80,
      CourseField.instructor => 120,
      _ => null,
    };
    if (max != null) {
      if (text.isEmpty) {
        return 'Enter the course ${field.name}.';
      }
      if (text.length > max) return 'Use at most $max characters.';
    }
    if (field == CourseField.color &&
        !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(text)) {
      return 'Enter a color as #RRGGBB.';
    }
    if (field == CourseField.credits && text.isNotEmpty) {
      final credits = double.tryParse(text);
      if (credits == null || !credits.isFinite || credits < 0 || credits > 30) {
        return 'Enter credits between 0 and 30, or leave blank.';
      }
    }
    return null;
  }

  CourseDocument document(
    DocumentMetadata metadata, {
    String room = '',
    String? grade,
  }) {
    if (CourseField.values.any((field) => error(field) != null)) {
      throw const FormatException('Invalid course fields.');
    }
    return CourseDocument(
      metadata: metadata,
      code: value(CourseField.code),
      title: value(CourseField.title),
      term: value(CourseField.term),
      instructor: value(CourseField.instructor),
      color: value(CourseField.color).toUpperCase(),
      credits: double.tryParse(value(CourseField.credits)),
      room: room,
      grade: grade,
    );
  }
}

CourseDocument archiveCourse(CourseDocument course) =>
    PlanningDocument.fromFields(course.metadata, DocumentKind.course, {
      ...course.fields,
      'archived': true,
    }) as CourseDocument;
