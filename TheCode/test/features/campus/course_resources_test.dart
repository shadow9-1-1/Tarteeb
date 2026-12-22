import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/planning_store.dart';

void main() {
  final metadata = DocumentMetadata(id: 'reading', ownerId: 'alice');
  CourseResourceDocument item({
    String? url,
    String notes = '',
    String course = 'course-1',
  }) => CourseResourceDocument(
    metadata: metadata,
    courseId: course,
    url: url,
    notes: notes,
  );

  test('accepts links, text and both, with one stable Campus course link', () {
    for (final record in [
      item(url: 'https://example.edu:8443/a?part=2#start'),
      item(notes: 'First line\nSecond line'),
      item(url: 'HTTP://example.org', notes: 'Read this'),
    ]) {
      expect(record.links, [(kind: DocumentKind.course, id: 'course-1')]);
      expect(record.mode, TaskMode.campus);
      const codec = DocumentCodecs.courseResources;
      final wire = codec.toFirestore(record);
      expect(
        codec
            .fromFirestore('reading', 'alice', wire, hasPendingWrites: true)
            .fields,
        record.fields,
      );
      expect(
        () => codec.fromFirestore('reading', 'alice', {
          ...wire,
          'mode': 'personal',
        }, hasPendingWrites: true),
        throwsFormatException,
      );
    }
    expect(
      AppRoutes.destination('/campus/resources/course-1'),
      '/campus/resources/course-1',
    );
    expect(AppRoutes.destination('/personal/resources/course-1'), isNull);
    expect(AppRoutes.destination('/campus/resources/a/b'), isNull);
  });

  test(
    'rejects missing content, bad IDs, unsafe links and oversized input',
    () {
      expect(() => item(notes: '  \n '), throwsFormatException);
      expect(
        () => item(course: 'bad/id', notes: 'test'),
        throwsFormatException,
      );
      expect(() => item(notes: 'x' * 10001), throwsFormatException);
      expect(item(notes: 'x' * 10000).notes.length, 10000);
      for (final link in [
        '',
        'example.org',
        '/relative',
        '//example.org',
        'javascript:alert(1)',
        'data:text/plain,hi',
        'file:///local',
        'https://',
        'http:///no-host',
        'https://user:pass@example.edu',
        'https://a..b',
        'http://a b',
        'https://example.edu:0',
        'http://example.org:65536',
        'https://example.edu/a\\b',
        'https://example.org/${'a' * 2048}',
      ]) {
        expect(
          () => item(url: link, notes: 'Text'),
          throwsFormatException,
          reason: link,
        );
      }
    },
  );

  test(
    'queries only active resources of the specified course in Campus',
    () async {
      final store = ControlledPlanningStore();
      final repository = firestorePlanningRepositories(store).courseResources;
      store.records.addAll([
        item(course: 'second', notes: 'Different course'),
        CourseResourceDocument(
          metadata: DocumentMetadata(id: 'old', ownerId: 'alice'),
          courseId: 'course-1',
          notes: 'Archived',
          archived: true,
        ),
      ]);
      final items = await repository.forCourse('course-1');
      expect(items.single.metadata.id, 'resource-1');
      expect(() => items.clear(), throwsUnsupportedError);
      expect(store.reads, {TaskMode.campus: 1});
      expect(
        (await repository.forCourse('second')).single.notes,
        'Different course',
      );
      expect(await repository.list(TaskMode.personal), isEmpty);
    },
  );
}
