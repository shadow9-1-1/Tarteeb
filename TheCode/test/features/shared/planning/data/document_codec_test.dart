import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../../support/planning_documents.dart';

void main() {
  final samples = sampleDocuments('sample-owner');
  DocumentCodec<PlanningDocument> codecFor(PlanningDocument doc) =>
      DocumentCodecs.all.singleWhere((codec) => codec.kind == doc.kind);

  for (final sample in samples) {
    final codec = codecFor(sample);
    final id = sample.metadata.id;
    test('$id round trips Firestore timestamps and portable JSON', () {
      final wire = codec.toFirestore(sample);
      final restored = codec.fromFirestore(id, 'sample-owner', wire);
      expect(restored.runtimeType, sample.runtimeType);
      expect(codec.toFirestore(restored), wire);
      expect(restored.metadata.createdAt!.microsecond, 456);
      final json =
          jsonDecode(jsonEncode(codec.toJson(sample))) as Map<String, dynamic>;
      expect(codec.toJson(codec.fromJson(id, 'sample-owner', json)), json);
    });
    test(
      '$id rejects changed owner, missing/unknown fields and future schema',
      () {
        final wire = codec.toFirestore(sample);
        for (final data in [
          {...wire, 'ownerId': 'another-owner'},
          {...wire, 'schemaVersion': 2},
          {...wire, 'schemaVersion': 1.0},
          {...wire, 'unexpected': true},
          Map<String, dynamic>.from(wire)..remove('createdAt'),
          Map<String, dynamic>.from(wire)..remove(sample.fields.keys.first),
        ]) {
          expect(
            () => codec.fromFirestore(id, 'sample-owner', data),
            throwsFormatException,
          );
        }
      },
    );
  }

  void invalid(DocumentKind kind, Map<String, dynamic> changes) {
    final sample = samples.firstWhere((doc) => doc.kind == kind);
    final codec = codecFor(sample);
    expect(
      () => codec.fromFirestore(sample.metadata.id, 'sample-owner', {
        ...codec.toFirestore(sample),
        ...changes,
      }),
      throwsFormatException,
    );
  }

  test(
    'pending audit timestamps are explicit; event times never unresolved',
    () {
      final task = samples.whereType<TaskDocument>().first;
      final data = DocumentCodecs.tasks.toFirestore(task)..['updatedAt'] = null;
      expect(
        () => DocumentCodecs.tasks.fromFirestore(
          task.metadata.id,
          'sample-owner',
          data,
        ),
        throwsFormatException,
      );
      final pending = DocumentCodecs.tasks.fromFirestore(
        task.metadata.id,
        'sample-owner',
        data,
        hasPendingWrites: true,
      );
      expect(pending.metadata.updatedAt, isNull);
      expect(pending.metadata.createdAt, task.metadata.createdAt);
      expect(pending.metadata.hasPendingTimestamps, isTrue);
      expect(() => DocumentCodecs.tasks.toJson(pending), throwsFormatException);
      invalid(DocumentKind.focus, {'startedAt': null});
    },
  );

  test('rejects wrong timestamp types, submicrosecond precision and audit reversal', () {
    invalid(DocumentKind.task, {'createdAt': '2026-11-29T08:00:00.000Z'});
    invalid(DocumentKind.task, {'createdAt': Timestamp(100, 1)});
    invalid(DocumentKind.task, {
      'updatedAt': Timestamp.fromDate(DateTime.utc(2020)),
    });
  });

  test('normalizes offset instants to UTC while retaining local dates', () {
    final metadata = samples.first.metadata;
    final task = TaskDocument(
      metadata: metadata,
      mode: TaskMode.personal,
      title: 'Test',
      dueAt: DateTime.parse('2026-11-29T10:00:00.123456+02:00'),
    );
    expect(task.dueAt, DateTime.utc(2026, 11, 29, 8, 0, 0, 123, 456));
    expect(task.dueAt!.isUtc, isTrue);
    final json = DocumentCodecs.tasks.toJson(task)
      ..['dueAt'] = '2026-11-29T10:00:00+02:00';
    expect(
      () => DocumentCodecs.tasks.fromJson(metadata.id, metadata.ownerId, json),
      throwsFormatException,
    );
  });

  test('validates local dates, ranges, recurrence and actual IANA zones', () {
    for (final date in [
      '2026-02-29',
      '2026-04-31',
      '2026-13-01',
      '2026-1-01',
      '0000-01-01',
    ]) {
      invalid(DocumentKind.habit, {'startDate': date});
    }
    invalid(DocumentKind.habit, {
      'weekdays': [1, 1],
    });
    invalid(DocumentKind.habit, {
      'weekdays': [1.0],
    });
    invalid(DocumentKind.habit, {'weekdays': []});
    invalid(DocumentKind.habit, {'reminderMinute': 1440});
    invalid(DocumentKind.meeting, {'weekday': 0});
    invalid(DocumentKind.meeting, {'endMinute': 540});
    invalid(DocumentKind.meeting, {'validUntil': '2026-01-01'});
    invalid(DocumentKind.habit, {'timeZone': 'Mars/Olympus'});
    final habit = HabitDocument(
      metadata: samples.first.metadata,
      title: 'Leap day',
      weekdays: [7, 1],
      timeZone: 'Africa/Cairo',
      startDate: '2028-02-29',
    );
    expect(habit.weekdays, [1, 7]);
  });

  test('enforces mode constraints and same-mode link shapes', () {
    invalid(DocumentKind.course, {'mode': 'personal'});
    invalid(DocumentKind.meeting, {'mode': 'personal'});
    invalid(DocumentKind.habit, {'mode': 'campus'});
    invalid(DocumentKind.task, {'mode': 'personal'}); // course link present
    invalid(DocumentKind.task, {'courseId': '../another-owner/course'});
    invalid(DocumentKind.focus, {'courseId': 'course-1'}); // two source links
    invalid(DocumentKind.calendar, {'sourceId': null});
    invalid(DocumentKind.calendar, {'sourceType': 'habit'});
  });

  test(
    'validates required strings, enums, lists, numbers and time semantics',
    () {
      invalid(DocumentKind.task, {'title': '   '});
      invalid(DocumentKind.task, {'status': 'done'});
      invalid(DocumentKind.task, {'priority': 'urgent'});
      invalid(DocumentKind.task, {
        'tags': ['a', 'a'],
      });
      invalid(DocumentKind.task, {
        'tags': [5],
      });
      invalid(DocumentKind.task, {'estimatedMinutes': 1.5});
      invalid(DocumentKind.task, {
        'dueDate': '2026-12-01',
      }); // dueAt already set
      invalid(DocumentKind.task, {'startsAt': Timestamp.now()});
      invalid(DocumentKind.course, {'credits': double.nan});
      invalid(DocumentKind.course, {'credits': double.infinity});
      invalid(DocumentKind.course, {'color': 'purple'});
      invalid(DocumentKind.focus, {'durationSeconds': 1801});
      invalid(DocumentKind.focus, {
        'endedAt': Timestamp.fromDate(DateTime.utc(2000)),
      });
      invalid(DocumentKind.calendar, {
        'endsAt': Timestamp.fromDate(DateTime.utc(2000)),
      });
    },
  );

  test(
    'document collections are defensive and task adapter preserves UI fields',
    () {
      final tags = ['project'];
      final task = TaskDocument(
        metadata: samples.first.metadata,
        mode: TaskMode.personal,
        title: 'Task',
        tags: tags,
        dueDate: '2026-12-01',
        startsAt: DateTime.utc(2026, 12, 1, 10),
        endsAt: DateTime.utc(2026, 12, 1, 11),
      );
      tags.add('changed');
      expect(task.tags, ['project']);
      expect(() => task.tags.add('mutable'), throwsUnsupportedError);
      expect(() => task.fields['title'] = 'changed', throwsUnsupportedError);
      (DocumentCodecs.tasks.toFirestore(task)['tags'] as List).add('wire-only');
      expect(task.tags, ['project']);
      expect(task.toDomain().mode, TaskMode.personal);
      expect(task.toDomain().title, 'Task');
      expect(task.toDomain().dueDate, '2026-12-01');
      expect(task.toDomain().startsAt, DateTime.utc(2026, 12, 1, 10));
      expect(task.toDomain().endsAt, DateTime.utc(2026, 12, 1, 11));
    },
  );

  test('rejects invalid identities and profile path mismatch', () {
    for (final id in ['', '.', '..', 'owner/task', '__reserved__']) {
      expect(
        () => DocumentMetadata(id: id, ownerId: 'owner'),
        throwsFormatException,
      );
    }
    expect(
      () => UserDocument(
        metadata: DocumentMetadata(id: 'other', ownerId: 'owner'),
        displayName: 'Name',
        timeZone: 'UTC',
      ),
      throwsFormatException,
    );
  });

  test('every documented JSON example decodes and round trips', () {
    final examples = jsonDecode(
      File('docs/schema/examples.json').readAsStringSync(),
    ) as List;
    final covered = <DocumentKind>{};
    for (final example in examples) {
      final path = (example['path'] as String).split('/');
      final collection = path.length == 2 ? 'users' : path[2];
      final codec = DocumentCodecs.all.singleWhere(
        (c) => c.kind.collection == collection,
      );
      final json = Map<String, dynamic>.from(example['data'] as Map);
      expect(codec.toJson(codec.fromJson(path.last, path[1], json)), json);
      covered.add(codec.kind);
    }
    expect(
      covered,
      unorderedEquals(DocumentKind.values),
      reason:
          'Every collection needs an example for the rules isolation suite.',
    );
  });
}
