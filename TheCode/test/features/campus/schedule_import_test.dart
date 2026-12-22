import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/l10n/app_strings.dart';
import 'package:tarteeb/features/campus/application/schedule_import_view_model.dart';
import 'package:tarteeb/features/campus/data/ss_to_ical.dart';
import 'package:tarteeb/features/campus/domain/university_schedule.dart';
import 'package:tarteeb/features/campus/presentation/schedule_import_dialog.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';

import '../../support/navigation.dart';

final fixture = File('test/fixtures/ss_to_ical.ics').readAsStringSync();
UniversitySchedule parse(String data, [String term = 'Spring 2027']) =>
    SsToIcal.decode(utf8.encode(data), 'alice', term);

class _Repository implements ScheduleImportRepository {
  @override
  bool isCurrent = true;
  bool fail = false;
  int writes = 0;
  Completer<UniversitySchedule?>? gate;
  @override
  Future<UniversitySchedule?> choose(String term) async =>
      gate == null ? parse(fixture, term) : gate!.future;
  @override
  Future<int> save(UniversitySchedule schedule) async {
    writes++;
    if (fail) throw StateError('private');
    return schedule.meetings.length;
  }
}

void main() {
  test('companion List export imports split days with Cairo wall times', () {
    // Generated from the fictional List in tarteeb.test.cjs via scrap.js.
    final data = parse(
      File('test/fixtures/powercampus_list.ics').readAsStringSync(),
    );
    expect(data.courses.single.code, 'CS 402');
    expect(data.courses.single.title, 'Engineering, Systems and Design');
    expect(data.meetings.map((m) => m.validFrom), ['2027-01-31', '2027-02-01']);
    for (final slot in data.meetings) {
      expect(slot.meetingKind, MeetingKind.lab);
      expect(slot.startMinute, 720);
      expect(slot.endMinute, 839);
      expect(slot.validUntil, '2027-05-15');
      expect(slot.room, 'University, Block A, Room 012');
    }
  });

  test('actual SS-to-ical output creates two courses with three linked weekly slots', () {
    final data = parse(fixture);
    expect(data.courses.map((c) => c.code), ['CS402', 'MATH301']);
    expect(data.meetings.map((m) => m.weekday), [1, 3, 7]);
    expect(data.meetings.map((m) => m.meetingKind), MeetingKind.values);
    expect(data.meetings.first.courseId, data.courses.first.metadata.id);
    expect(data.meetings[1].courseId, data.courses.first.metadata.id);
    expect(data.meetings.last.courseId, data.courses.last.metadata.id);
    final slot = data.meetings.first;
    expect(slot.startMinute, 570);
    expect(slot.endMinute, 645);
    expect(slot.validFrom, '2027-01-18');
    expect(slot.validUntil, '2027-05-20');
    expect(slot.room, 'University, Block A, 101');
    expect(slot.timeZone, 'Africa/Cairo');
    expect(data.firstClass, DateTime.utc(2027, 1, 17));
  });

  test('folded titles, new calendar UIDs and duplicate rows retain identity across exports', () {
    final row = fixture.substring(
      fixture.indexOf('BEGIN:VEVENT'),
      fixture.indexOf('END:VEVENT') + 'END:VEVENT'.length,
    );
    final other = parse(
      fixture
          .replaceFirst(row, '$row\r\n$row')
          .replaceAll('Software Engineering', 'Software Engi\r\n neering')
          .replaceAll(RegExp(r'UID:.*'), 'UID:changed'),
      ' spring   2027 ',
    );
    final initial = parse(fixture);
    expect(
      other.meetings.map((m) => m.metadata.id),
      initial.meetings.map((m) => m.metadata.id),
    );
    expect(
      parse(fixture, 'Fall 2027').courses.first.metadata.id,
      isNot(initial.courses.first.metadata.id),
    );
  });

  test('unsupported calendars and invalid rows reject the whole file', () {
    for (final input in [
      '   ',
      'BEGIN:VCALENDAR',
      fixture.replaceFirst('adamgibbons/ics', 'other'),
      fixture.replaceFirst('WEEKLY', 'DAILY'),
      fixture.replaceFirst('20270118T093000', '20270230T093000'),
      fixture.replaceFirst('T104500', 'T093000'),
      fixture.replaceFirst('Tutorial', 'Exam'),
      fixture.replaceFirst('20270520', '20260101'),
      fixture.replaceFirst('END:VEVENT', 'BEGIN:VALARM'),
      fixture.replaceFirst('Block A', 'a' * 100),
      fixture.replaceFirst('Software Engineering', ' - ' * 10000),
    ]) {
      expect(() => parse(input), throwsA(ScheduleProblem.unsupported));
    }
    expect(() => parse(''), throwsA(ScheduleProblem.empty));
    expect(
      () => SsToIcal.decode(Uint8List(scheduleByteLimit + 1), 'alice', 'Fall'),
      throwsA(ScheduleProblem.size),
    );
  });

  test('a revoked account cannot review a late picker result', () async {
    final repo = _Repository()..gate = Completer();
    final scope = ProviderContainer(
      overrides: [scheduleImportRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(scope.dispose);
    scope.listen(scheduleImportProvider, (_, _) {});
    final model = scope.read(scheduleImportProvider.notifier);
    final pending = model.choose('Fall');
    repo.isCurrent = false;
    repo.gate!.complete(parse(fixture));
    await pending;
    expect(scope.read(scheduleImportProvider).problem, ScheduleProblem.access);
    expect(scope.read(scheduleImportProvider).schedule, isNull);
    await model.save();
    expect(repo.writes, 0);
  });

  Future<void> mount(
    WidgetTester tester,
    _Repository repo, {
    String locale = 'en',
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [scheduleImportRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          locale: Locale(locale),
          supportedLocales: appLocales,
          localizationsDelegates: appDelegates,
          home: const Scaffold(body: ScheduleImportDialog()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'requires term, reviews without writing, retries safely and reports count',
    (tester) async {
      final repo = _Repository()..fail = true;
      await mount(tester, repo);
      Future<void> tap(String text) => tapVisible(tester, find.text(text));
      await tap('Choose .ics file');
      expect(find.text('Enter a term of 1 to 80 characters.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Spring 2027');
      await tap('Choose .ics file');
      expect(find.text('Review schedule'), findsOneWidget);
      expect(find.text('CS402 · Software Engineering'), findsOneWidget);
      await tap('Change file');
      expect(repo.writes, 0);
      await tap('Choose .ics file');
      await tap('Confirm import');
      expect(find.textContaining('Import not confirmed'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      repo.fail = false;
      await tap('Confirm import');
      expect(find.text('Weekly classes added: 3'), findsOneWidget);
      expect(repo.writes, 2);
    },
  );
  testWidgets('Arabic picker dismissal preserves term and writes nothing', (
    tester,
  ) async {
    final repo = _Repository()
      ..gate = (Completer<UniversitySchedule?>()..complete(null));
    await mount(tester, repo, locale: 'ar');
    await tester.enterText(find.byType(TextFormField), 'ربيع ٢٠٢٧');
    await tapVisible(tester, find.textContaining('اختيار ملف'));
    expect(find.text('ربيع ٢٠٢٧'), findsOneWidget);
    expect(repo.writes, 0);
  });
}
