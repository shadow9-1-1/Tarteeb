import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/campus/application/course_providers.dart';
import 'package:tarteeb/features/campus/domain/course_form.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/planning_store.dart';

Map<CourseField, String> validFields() => {
  CourseField.code: ' CS101 ',
  CourseField.title: ' Computing ',
  CourseField.term: ' Fall 2026 ',
  CourseField.instructor: ' Dr. Ali ',
  CourseField.color: ' #abcdef ',
  CourseField.credits: ' 3.5 ',
};

void main() {
  test(
    'normalizes fields, preserves identity and room, supports no credits',
    () {
      final metadata = DocumentMetadata(id: 'stable-id', ownerId: 'alice');
      final course = CourseForm(validFields()).document(metadata, room: 'A12');
      expect(course.metadata, same(metadata));
      expect(course.code, 'CS101');
      expect(course.instructor, 'Dr. Ali');
      expect(course.color, '#ABCDEF');
      expect(course.credits, 3.5);
      expect(course.room, 'A12');
      expect(course.mode, TaskMode.campus);
      expect(
        CourseForm({...validFields(), CourseField.credits: ''})
            .document(metadata)
            .credits,
        isNull,
      );
    },
  );

  test('required fields and schema length limits are enforced', () {
    for (final (field, max) in [
      (CourseField.code, 24),
      (CourseField.title, 160),
      (CourseField.term, 80),
      (CourseField.instructor, 120),
    ]) {
      expect(
        CourseForm({...validFields(), field: '  '}).error(field),
        isNotNull,
      );
      expect(
        CourseForm({...validFields(), field: 'x' * max}).error(field),
        isNull,
      );
      expect(
        CourseForm({...validFields(), field: 'x' * (max + 1)}).error(field),
        isNotNull,
      );
    }
    for (final color in ['', 'red', '#123', '#12345G', '#12345678']) {
      expect(
        CourseForm({...validFields(), CourseField.color: color})
            .error(CourseField.color),
        isNotNull,
      );
    }
    for (final credits in ['NaN', 'Infinity', '-1', '30.01', 'abc']) {
      expect(
        CourseForm({...validFields(), CourseField.credits: credits})
            .error(CourseField.credits),
        isNotNull,
      );
    }
    for (final credits in ['0', '30', '0.5', '']) {
      expect(
        CourseForm({...validFields(), CourseField.credits: credits})
            .error(CourseField.credits),
        isNull,
      );
    }
  });

  test('archive retains all course fields and stable metadata', () {
    final course = CourseForm(validFields()).document(
      DocumentMetadata(id: 'course-1', ownerId: 'alice'),
      room: 'Lab',
    );
    final archived = archiveCourse(course);
    expect(archived.metadata, same(course.metadata));
    expect(archived.fields, {...course.fields, 'archived': true});
    expect(course.archived, isFalse);
  });

  test('linked-record query is Campus-only, matches stable IDs and excludes archives', () async {
    final store = ControlledPlanningStore();
    store.records.add(
      TaskDocument(
        metadata: DocumentMetadata(id: 'old', ownerId: 'alice'),
        mode: TaskMode.campus,
        archived: true,
        title: 'Old',
        courseId: 'course-1',
      ),
    );
    final container = ProviderContainer(
      overrides: [
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(store),
        ),
      ],
    );
    addTearDown(container.dispose);
    final links = await container.read(courseLinksProvider('course-1').future);
    expect(
      links.map((r) => r.metadata.id),
      containsAll(['task-1', 'meeting-1']),
    );
    expect(links.map((r) => r.metadata.id), isNot(contains('old')));
    expect(store.reads.keys, [TaskMode.campus]);
    expect(
      await container.read(courseLinksProvider('missing').future),
      isEmpty,
    );
    expect(() => links.clear(), throwsUnsupportedError);
  });
}
