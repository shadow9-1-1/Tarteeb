import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/application/study_focus.dart';
import 'package:tarteeb/features/campus/domain/course_detail.dart';
import 'package:tarteeb/features/campus/domain/course_event_form.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/course_details.dart';
import '../../support/planning_store.dart';

void main() {
  final course = courseDetailsFixture().courses.first;
  DocumentMetadata meta(String id) => DocumentMetadata(
    id: id,
    ownerId: 'alice',
    createdAt: courseNow,
    updatedAt: courseNow,
  );
  CourseEventForm form(String duration) => CourseEventForm(
    study: true,
    date: '2027-01-12',
    time: '09:15',
    duration: duration,
    zone: 'Africa/Cairo',
  );
  final plan = form('35').document(meta('plan'), course);

  test('plans require a valid course, wall time and whole timer duration', () {
    for (final invalid in [
      null,
      courseDetailsFixture(owner: 'bob').courses.first,
      courseDetailsFixture(archived: true).courses.first,
    ]) {
      expect(
        () => form('35').document(meta('plan'), invalid),
        throwsFormatException,
      );
    }
    for (final duration in ['', '0', '-1', '2.5', '181', '1e2']) {
      expect(form(duration).errors, contains(CourseEventField.duration));
      expect(
        () => form(duration).document(meta('plan'), course),
        throwsFormatException,
      );
    }
    for (final duration in ['1', '180']) {
      expect(
        form(duration).document(meta('plan'), course).durationMinutes,
        int.parse(duration),
      );
    }
    const gap = CourseEventForm(
      study: true,
      date: '2026-03-08',
      time: '02:30',
      duration: '35',
      zone: 'America/New_York',
    );
    expect(gap.errors, contains(CourseEventField.time));
  });

  test(
    'Firestore round trip preserves the plan and rejects malformed links',
    () {
      const codec = DocumentCodecs.calendar;
      final saved = codec.fromFirestore(
        'plan',
        'alice',
        codec.toFirestore(plan),
      );
      expect(saved.isStudySession, isTrue);
      expect(saved.isExam, isFalse);
      expect(saved.sourceId, 'course-a');
      expect(saved.startsAt, DateTime.utc(2027, 1, 12, 7, 15));
      expect(saved.endsAt, DateTime.utc(2027, 1, 12, 7, 50));
      expect(saved.location, isNull);
      for (final patch in [
        {'mode': 'personal'},
        {'sourceId': null},
        {'sourceType': 'task'},
        {'durationMinutes': 34},
        {'location': 'Hall A'},
        {'eventType': 'exam'},
        {
          'durationMinutes': 181,
          'endsAt': saved.startsAt.add(const Duration(minutes: 181)),
        },
      ]) {
        expect(
          () => PlanningDocument.fromFields(saved.metadata, saved.kind, {
            ...saved.fields,
            ...patch,
          }),
          throwsFormatException,
        );
      }
    },
  );

  test('Campus route resolves current owner and active course by ID', () async {
    expect(
      AppRoutes.destination('/campus/focus?study=plan&minutes=1'),
      '/campus/focus?study=plan',
    );
    expect(
      AppRoutes.destination('/personal/focus?study=plan'),
      '/personal/focus',
    );
    expect(AppRoutes.destination('/campus/focus?study=a%2Fb'), '/campus/focus');
    final store = ControlledPlanningStore()..records.addAll([course, plan]);
    final repos = firestorePlanningRepositories(store);
    Future<FocusStudyLink?> resolve() =>
        resolveStudyFocus(repos, 'alice', 'plan');
    final link = (await resolve())!;
    expect(link.courseId, course.metadata.id);
    expect(link.minutes, 35);
    await expectLater(
      resolveStudyFocus(repos, 'bob', 'plan'),
      throwsA(isA<RepositoryFailure>()),
    );
    expect(await resolveStudyFocus(repos, 'alice', 'missing'), isNull);
    store.records.remove(course);
    expect(await resolve(), isNull);
    store.records.add(courseDetailsFixture(archived: true).courses.first);
    expect(await resolve(), isNull);
  });

  test('only Campus focus restores a paused plan and excludes paused time', () {
    final link = FocusStudyLink(
      id: 'plan',
      courseId: 'course-a',
      courseLabel: 'CS402',
      minutes: 35,
    );
    FocusTimer start(TaskMode mode, FocusPhase phase) => FocusTimer.start(
      owner: 'alice',
      mode: mode,
      phase: phase,
      settings: FocusSettings.defaults,
      now: courseNow,
      studyLink: link,
    );
    expect(
      () => start(TaskMode.personal, FocusPhase.focus),
      throwsArgumentError,
    );
    expect(
      () => start(TaskMode.campus, FocusPhase.shortBreak),
      throwsArgumentError,
    );
    final running = start(TaskMode.campus, FocusPhase.focus);
    expect(running.remainingAt(courseNow), const Duration(minutes: 35));
    final paused = running.pause(courseNow.add(const Duration(seconds: 30)));
    final restored = FocusTimer.fromJson(jsonDecode(jsonEncode(paused)));
    expect(restored.studyLink!.id, 'plan');
    expect(restored.studyLink!.courseId, 'course-a');
    expect(restored.sessionId, running.sessionId);
    expect(
      () => FocusTimer.fromJson({...paused.toJson(), 'mode': 'personal'}),
      throwsFormatException,
    );
    final finished = restored
        .resume(courseNow.add(const Duration(minutes: 10)))
        .finish(courseNow.add(const Duration(minutes: 10, seconds: 35)));
    expect(finished.focusedMilliseconds, 65000);
    expect(finished.studyLink!.minutes, 35);
  });

  test(
    'actual minutes sum active runs for only the matching plan and course',
    () {
      FocusDocument run(
        String id, {
        String courseId = 'course-a',
        String? planId = 'plan',
        bool archived = false,
      }) => FocusDocument(
        metadata: meta(id),
        mode: TaskMode.campus,
        courseId: courseId,
        studySessionId: planId,
        archived: archived,
        startedAt: courseNow,
        endedAt: courseNow.add(const Duration(minutes: 1)),
        durationSeconds: 35,
      );
      final records = PlanningRecords(
        ownerId: 'alice',
        timeZone: 'UTC',
        courses: [course],
        calendar: [plan, form('10').document(meta('another'), course)],
        focus: [
          run('one'),
          run('two'),
          run('other', courseId: 'course-b'),
          run('old', archived: true),
          run('unlinked', planId: null),
        ],
      );
      final sessions = CourseDetailCalculator.compute(
        records,
        'course-a',
        courseNow,
      )!.studySessions;
      expect(sessions.map((s) => s.plan.metadata.id), ['another', 'plan']);
      expect(sessions.map((s) => s.focusedSeconds), [0, 70]);
      expect(sessions.last.actualMinutes, 1);
    },
  );
}
