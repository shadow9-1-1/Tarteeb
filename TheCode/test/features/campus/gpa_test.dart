import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/campus/domain/course_form.dart';
import 'package:tarteeb/features/campus/domain/gpa.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';

void main() {
  final now = DateTime.utc(2026, 12, 1);
  DocumentMetadata meta(String id, {String owner = 'alice'}) =>
      DocumentMetadata(id: id, ownerId: owner, createdAt: now, updatedAt: now);
  UserDocument profile([Map<String, double>? scale]) => UserDocument(
    metadata: meta('alice'),
    displayName: 'Alice',
    timeZone: 'UTC',
    gradingScale: scale,
  );
  CourseDocument course(
    String id,
    String? grade,
    double? credits, {
    bool archived = false,
    String owner = 'alice',
  }) => CourseDocument(
    metadata: meta(id, owner: owner),
    code: 'CS',
    title: 'Course',
    term: id,
    credits: credits,
    grade: grade,
    archived: archived,
  );

  test('credits weight grades across terms and a zero-point grade counts', () {
    final gpa = GpaEstimate.calculate(profile(), [
      course('a', 'A', 3),
      course('b', 'B', 1),
      course('c', 'F', 1),
      course('d', 'A', 20, archived: true),
      course('e', null, 3),
      course('f', 'A', 0),
      course('g', 'A', null),
    ]);
    expect(gpa.included, 3);
    expect(gpa.credits, 5);
    expect(gpa.qualityPoints, 15);
    expect(gpa.value, 3);
    expect(gpa.courses.length, 6);
    expect(GpaEstimate.calculate(profile(), [course('f', 'F', 3)]).value, 0);
  });

  test('no denominator produces no estimate, including a removed grade', () {
    final gpa = GpaEstimate.calculate(profile({'HD': 5, 'F': 0}), [
      course('alpha', 'A', 3),
      course('zero', 'HD', 0),
      course('none', 'HD', null),
      course('unknown', null, 3),
    ]);
    expect(gpa.value, isNull);
    expect(gpa.included, 0);
    expect(gpa.courses.first.grade, 'A');
    expect(GpaEstimate.calculate(profile(), []).value, isNull);
  });

  test(
    'configuring a scale revalues saved grades and keeps fractional credits',
    () {
      final original = GpaEstimate.calculate(profile(), [
        course('s', 'A', 1.5),
        course('w', 'B', 0.5),
      ]);
      final custom = original.updateScale(
        parseScale([(' a ', '5'), ('B', '2.5'), ('F', '0')]),
      );
      final estimate = GpaEstimate.calculate(custom, original.courses);
      expect(original.value, 3.75);
      expect(estimate.value, 4.375);
      expect(estimate.maximum, 5);
      expect(estimate.credits, 2);
      expect(custom.displayName, 'Alice');
      expect(() => custom.gradingScale!['A'] = 0, throwsUnsupportedError);
    },
  );

  test('scale rejects duplicate labels, invalid points, empty and unbounded scales', () {
    for (final pair in [
      ('a', '3'),
      ('', '1'),
      ('a b', '3'),
      ('F', '-1'),
      ('B', 'NaN'),
      ('B', 'Infinity'),
      ('X', '101'),
      ('F', ''),
    ]) {
      expect(() => parseScale([('A', '4'), pair]), throwsFormatException);
    }
    expect(() => parseScale([('X', '0'), ('Y', '0')]), throwsFormatException);
    expect(() => parseScale([('A', '4')]), throwsFormatException);
    expect(
      () => parseScale([for (var i = 0; i < 17; i++) ('G$i', '1')]),
      throwsFormatException,
    );
    expect(() => profile({'A': double.nan, 'F': 0}), throwsFormatException);
    expect(() => course('invalid', 'a', 1), throwsFormatException);
  });

  test('read and write preserve stable IDs and optional legacy fields', () {
    final saved = course('x', 'A-', 3);
    final original = GpaEstimate.calculate(profile(), [saved]);
    final edit = original.updateGrade(saved, 'B+', 2);
    expect(edit.metadata.id, 'x');
    expect(edit.credits, 2);
    expect(
      original.updateGrade(saved, null, 2).fields,
      isNot(contains('grade')),
    );
    expect(() => original.updateGrade(saved, 'ZZ', 2), throwsFormatException);
    expect(() => original.updateGrade(saved, 'A', -1), throwsFormatException);
    const codec = DocumentCodecs.courses;
    expect(
      codec.fromFirestore('x', 'alice', codec.toFirestore(edit)).grade,
      'B+',
    );
    const users = DocumentCodecs.users;
    final user = profile({'P': 4, 'F': 0});
    expect(
      users.fromJson('alice', 'alice', users.toJson(user)).gradingScale,
      user.gradingScale,
    );
    expect(profile().fields, isNot(contains('gradingScale')));
    expect(course('old', null, 2).fields, isNot(contains('grade')));
    expect(archiveCourse(edit).grade, 'B+');
  });

  test('repeated and foreign IDs are refused and only Campus has an estimator route', () {
    final first = course('x', 'B', 4);
    expect(
      () => GpaEstimate.calculate(profile(), [first, first]),
      throwsFormatException,
    );
    expect(
      () =>
          GpaEstimate.calculate(profile(), [course('x', 'A', 3, owner: 'bob')]),
      throwsFormatException,
    );
    expect(AppRoutes.destination('/campus/gpa'), '/campus/gpa');
    expect(AppRoutes.destination('/personal/gpa'), isNull);
  });
}
