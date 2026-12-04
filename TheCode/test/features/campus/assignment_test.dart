import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/domain/assignment_draft.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  CourseDocument course({String owner = 'alice', bool archived = false}) =>
      CourseDocument(
        metadata: DocumentMetadata(id: 'stable-course', ownerId: owner),
        code: 'CS101',
        title: 'Computing',
        term: 'Fall',
        archived: archived,
      );
  final metadata = DocumentMetadata(id: 'stable-assignment', ownerId: 'alice');
  test(
    'normalizes input, links by ID and retains every status/priority choice',
    () {
      for (final status in TaskStatus.values) {
        for (final priority in TaskPriority.values) {
          final task = AssignmentDraft(
            title: '  Report  ',
            notes: ' Notes ',
            dueDate: ' 2026-01-01 ',
            status: status,
            priority: priority,
          ).document(metadata, course());
          expect(task.metadata, same(metadata));
          expect(task.courseId, 'stable-course');
          expect(task.mode, TaskMode.campus);
          expect(task.title, 'Report');
          expect(task.notes, 'Notes');
          expect(task.dueDate, '2026-01-01');
          expect(task.status, status);
          expect(task.priority, priority);
        }
      }
    },
  );
  test(
    'title and strict calendar deadline are required; past dates are valid',
    () {
      for (final date in ['', '2026-02-30', '2026-2-1', 'not a date']) {
        expect(
          () => AssignmentDraft(
            title: 'Report',
            dueDate: date,
          ).document(metadata, course()),
          throwsA(
            isA<RepositoryFailure>().having(
              (e) => e.kind,
              'kind',
              FailureKind.invalidData,
            ),
          ),
        );
      }
      for (final title in [' ', 'x' * 161]) {
        expect(
          () => AssignmentDraft(
            title: title,
            dueDate: '2026-01-01',
          ).document(metadata, course()),
          throwsA(isA<RepositoryFailure>()),
        );
      }
    },
  );
  test(
    'foreign-owner and archived courses are rejected before persistence',
    () {
      const draft = AssignmentDraft(title: 'Report', dueDate: '2026-12-04');
      expect(
        () => draft.document(metadata, course(owner: 'bob')),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.forbidden,
          ),
        ),
      );
      expect(
        () => draft.document(metadata, course(archived: true)),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.conflict,
          ),
        ),
      );
    },
  );
  test('uncertain-write reconciliation requires matching saved fields', () {
    final draft = const AssignmentDraft(
      title: 'Report',
      dueDate: '2026-12-04',
    ).document(metadata, course());
    final decoded = PlanningDocument.fromFields(metadata, DocumentKind.task, {
      ...draft.fields,
    }) as TaskDocument;
    expect(sameAssignment(decoded, draft), isTrue);
    for (final patch in [
      {'courseId': 'other'},
      {'status': 'completed'},
      {'priority': 'high'},
      {'dueDate': '2026-12-05'},
      {'archived': true},
    ]) {
      expect(
        sameAssignment(
          PlanningDocument.fromFields(metadata, DocumentKind.task, {
            ...draft.fields,
            ...patch,
          }) as TaskDocument,
          draft,
        ),
        isFalse,
      );
    }
  });
  test('assignment links restore only to valid Campus destinations', () {
    for (final path in [
      '/campus/assignments/new',
      '/campus/courses/course-1/assignments/new',
    ]) {
      expect(AppRoutes.destination(path), path);
    }
    for (final path in [
      '/personal/assignments/new',
      '/campus/courses/users/bob/assignments/new',
      'https://example.com/campus/assignments/new',
      '/campus/courses/foreign%2Fcourse/assignments/new',
    ]) {
      expect(AppRoutes.destination(path), isNull);
    }
  });
}
