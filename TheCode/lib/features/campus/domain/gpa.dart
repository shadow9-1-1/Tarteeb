import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_mode.dart';

const defaultGradingScale = <String, double>{
  'A+': 4,
  'A': 4,
  'A-': 3.7,
  'B+': 3.3,
  'B': 3,
  'B-': 2.7,
  'C+': 2.3,
  'C': 2,
  'C-': 1.7,
  'D+': 1.3,
  'D': 1,
  'D-': 0.7,
  'F': 0,
};

String gpaNumber(double value) =>
    value.toString().replaceFirst(RegExp(r'\.0$'), '');

Map<String, double> parseScale(Iterable<(String, String)> rows) {
  final result = <String, double>{};
  for (final (label, input) in rows) {
    final grade = label.trim().toUpperCase();
    if (!gradeLabelPattern.hasMatch(grade)) {
      throw const FormatException(
        'Enter a grade such as A, B+ or HD. Use up to 12 letters, digits, dots, plus or minus signs.',
      );
    }
    if (result.containsKey(grade)) {
      throw FormatException('Grade $grade appears twice.');
    }
    final points = double.tryParse(input.trim());
    if (points == null || !points.isFinite || points < 0 || points > 100) {
      throw FormatException('Enter points from 0 to 100 for $grade.');
    }
    result[grade] = points;
  }
  if (result.length < 2 || result.length > 16) {
    throw const FormatException('Use 2 to 16 grades.');
  }
  if (!result.values.any((points) => points > 0)) {
    throw const FormatException(
      'Give at least one grade a positive point value.',
    );
  }
  return validateGradingScale(result);
}

class GpaEstimate {
  GpaEstimate._(
    this.profile,
    this.courses,
    this.scale,
    this.credits,
    this.qualityPoints,
    this.included,
  );
  final UserDocument profile;
  final List<CourseDocument> courses;
  final Map<String, double> scale;
  final double credits, qualityPoints;
  final int included;
  double? get value => credits > 0 ? qualityPoints / credits : null;
  double get maximum => scale.values.reduce((a, b) => a > b ? a : b);

  factory GpaEstimate.calculate(
    UserDocument profile,
    Iterable<CourseDocument> records,
  ) {
    final scale = profile.gradingScale ?? defaultGradingScale;
    final labels = scale.keys.toList()
      ..sort((a, b) {
        final order = scale[b]!.compareTo(scale[a]!);
        return order == 0 ? a.compareTo(b) : order;
      });
    final courses = <CourseDocument>[];
    final ids = <String>{};
    var credits = 0.0, weighted = 0.0;
    var included = 0;
    for (final course in records) {
      if (course.metadata.ownerId != profile.metadata.ownerId ||
          course.mode != TaskMode.campus ||
          !ids.add(course.metadata.id)) {
        throw const FormatException('Invalid course list.');
      }
      if (course.archived) continue;
      courses.add(course);
      final points = scale[course.grade];
      final weight = course.credits ?? 0;
      if (points == null || weight <= 0) continue;
      credits += weight;
      weighted += weight * points;
      included++;
    }
    courses.sort((a, b) {
      final term = a.term.compareTo(b.term);
      if (term != 0) return term;
      final code = a.code.compareTo(b.code);
      return code != 0 ? code : a.metadata.id.compareTo(b.metadata.id);
    });
    return GpaEstimate._(
      profile,
      List.unmodifiable(courses),
      Map.unmodifiable({for (final label in labels) label: scale[label]!}),
      credits,
      weighted,
      included,
    );
  }

  CourseDocument updateGrade(
    CourseDocument course,
    String? grade,
    double? credits,
  ) {
    if (!courses.contains(course) ||
        (grade != null && !scale.containsKey(grade))) {
      throw const FormatException(
        'Choose an active course and a grade from your scale.',
      );
    }
    final fields = {...course.fields, 'credits': credits}..remove('grade');
    if (grade != null) fields['grade'] = grade;
    return PlanningDocument.fromFields(course.metadata, course.kind, fields)
        as CourseDocument;
  }

  UserDocument updateScale(Map<String, double> mapping) =>
      PlanningDocument.fromFields(profile.metadata, profile.kind, {
        ...profile.fields,
        'gradingScale': mapping,
      }) as UserDocument;
}
