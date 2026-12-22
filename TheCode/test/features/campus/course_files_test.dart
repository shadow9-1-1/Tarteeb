import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/campus/application/course_file_view_model.dart';
import 'package:tarteeb/features/campus/domain/course_file.dart';
import 'package:tarteeb/features/campus/presentation/course_resources_screen.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';

import '../../support/navigation.dart';
import '../../support/planning_store.dart';

final pdf = Uint8List.fromList(ascii.encode('%PDF-1.4\n%%EOF\n'));
const id = 'abcdefghijklmnopqrst';

class _Files implements CourseFileRepository, CourseFilePicker {
  @override
  String ownerId = 'alice';
  @override
  bool isCurrent = true;
  final uploads = <String>[];
  CourseFile? stored;
  bool failUpload = false;
  bool failRead = false;
  Completer<SelectedFile?>? selection;
  Completer<void>? writing;
  Completer<Uint8List>? reading;
  Uint8List? saved;

  @override
  Future<SelectedFile?> pick() async =>
      selection == null ? SelectedFile('درس.pdf', pdf) : selection!.future;
  @override
  String newId() => id;
  @override
  Future<List<CourseFile>> list(String courseId) async {
    if (failRead) throw StateError('private path');
    return [if (stored?.courseId == courseId) stored!];
  }

  @override
  Future<void> upload(String courseId, String id, SelectedFile file) async {
    uploads.add(id);
    await writing?.future;
    if (failUpload) throw StateError('private path');
    stored = CourseFile(
      id: id,
      courseId: courseId,
      ownerId: ownerId,
      name: file.name,
      type: file.type,
      size: file.bytes.length,
      createdAt: DateTime.utc(2026),
    );
  }

  @override
  Future<Uint8List> download(CourseFile file) async =>
      reading?.future ?? Future.value(pdf);
  @override
  Future<void> remove(CourseFile file) async {
    stored = null;
  }

  @override
  Future<bool> save(CourseFile file, Uint8List bytes) async {
    saved = bytes;
    return true;
  }
}

void main() {
  test(
    'validates safe names, extension, actual size and file signature',
    () async {
      expect(SelectedFile('ملف.PDF', pdf).type, 'application/pdf');
      final jpeg = Uint8List.fromList([255, 216, 255, 224, 255, 217]);
      expect(SelectedFile('image.JPEG', jpeg).type, 'image/jpeg');
      for (final name in ['photo.png', 'x.jpg', 'a.svg', 'x.pdf.exe']) {
        expect(() => SelectedFile(name, pdf), throwsA(FileProblem.format));
      }
      for (final name in [
        '../x.pdf',
        'C:\\a.pdf',
        '.pdf',
        'x\u202epdf.pdf',
        '${"x" * 117}.pdf',
      ]) {
        expect(() => SelectedFile(name, pdf), throwsA(FileProblem.name));
      }
      expect(
        () => SelectedFile('empty.pdf', Uint8List(0)),
        throwsA(FileProblem.size),
      );
      expect(
        () => SelectedFile('cut.pdf', pdf.sublist(0, 8)),
        throwsA(FileProblem.format),
      );
      final max = Uint8List(maxCourseFileBytes);
      max.setRange(0, 5, pdf);
      max.setRange(max.length - 5, max.length, ascii.encode('%%EOF'));
      expect(SelectedFile('a.pdf', max).bytes.length, maxCourseFileBytes);
      await expectLater(
        readCourseBytes(
          Stream.fromIterable([
            max,
            [0],
          ]),
        ),
        throwsA(FileProblem.size),
      );
    },
  );

  late _Files files;
  setUp(() => files = _Files());

  ProviderContainer container() {
    final scope = ProviderContainer(
      overrides: [
        courseFileRepositoryProvider.overrideWithValue(files),
        courseFilePickerProvider.overrideWithValue(files),
      ],
    );
    addTearDown(scope.dispose);
    scope.listen(courseFileViewModelProvider('course-1'), (_, _) {});
    return scope;
  }

  final provider = courseFileViewModelProvider('course-1');

  test(
    'drops late picker results and does not save bytes after logout',
    () async {
      final scope = container();
      final model = scope.read(provider.notifier);
      files.selection = Completer();
      final pending = model.pick();
      files.isCurrent = false;
      files.selection!.complete(SelectedFile('test.pdf', pdf));
      await pending;
      expect(scope.read(provider).problem, FileProblem.access);
      expect(scope.read(provider).name, isNull);
      expect(files.uploads, isEmpty);
      files.isCurrent = true;
      files.selection = null;
      await model.pick();
      await model.upload();
      files.reading = Completer();
      final saving = model.download(files.stored!);
      files.isCurrent = false;
      files.reading!.complete(pdf);
      await saving;
      expect(files.saved, isNull);
      expect(scope.read(provider).problem, FileProblem.access);
    },
  );

  test(
    'rejects files from another course and prevents duplicate submissions',
    () async {
      final scope = container();
      final model = scope.read(provider.notifier);
      await model.pick();
      files.writing = Completer();
      final pending = model.upload();
      await model.upload();
      expect(files.uploads, [id]);
      files.writing!.complete();
      await pending;
      await files.upload('different', id, SelectedFile('test.pdf', pdf));
      await model.remove(files.stored!);
      expect(files.stored, isNotNull);
      expect(scope.read(provider).problem, FileProblem.access);
    },
  );

  Future<void> mount(WidgetTester tester, {bool live = true}) async {
    await tester.pumpWidget(const SizedBox.shrink());
    final store = ControlledPlanningStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          courseFileRepositoryProvider.overrideWithValue(files),
          courseFilePickerProvider.overrideWithValue(files),
          liveDashboardEnabledProvider.overrideWithValue(live),
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(store),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [CourseResourcesScreen(courseId: 'course-1')],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'cancel, resume, review, retry, reload, save and confirm removal',
    (tester) async {
      Future<void> tap(String text) => tapVisible(tester, find.text(text));
      await mount(tester);
      files.selection = Completer()..complete(null);
      await tap('Attach file');
      expect(find.text('Selection cancelled.'), findsOneWidget);
      files.selection = Completer();
      await tester.tap(find.text('Attach file'));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      files.selection!.complete(SelectedFile('درس.pdf', pdf));
      await tester.pumpAndSettle();
      expect(find.text('Upload file'), findsOneWidget);
      await tap('Cancel');
      expect(files.uploads, isEmpty);
      files.selection = null;
      files.failUpload = true;
      await tap('Attach file');
      await tap('Upload file');
      expect(find.textContaining('private path'), findsNothing);
      files.failUpload = false;
      await tap('Retry upload');
      expect(files.uploads, [id, id]);
      expect(files.stored!.courseId, 'course-1');
      expect(find.text('File attached.'), findsOneWidget);
      await mount(tester);
      expect(find.text('درس.pdf'), findsOneWidget);
      await tap('Save a copy');
      expect(files.saved, pdf);
      await tapVisible(tester, find.byTooltip('Remove file'));
      await tap('Cancel');
      expect(files.stored, isNotNull);
      await tapVisible(tester, find.byTooltip('Remove file'));
      await tap('Remove file');
      expect(files.stored, isNull);
      expect(find.text('درس.pdf'), findsNothing);
    },
  );

  testWidgets('read failures can retry and demo has no file controls', (
    tester,
  ) async {
    files.failRead = true;
    await mount(tester);
    expect(find.text('Could not load files.'), findsOneWidget);
    files.failRead = false;
    await tapVisible(tester, find.text('Retry'));
    expect(find.text('Could not load files.'), findsNothing);
    await mount(tester, live: false);
    expect(find.text('Attach file'), findsNothing);
  });
}
