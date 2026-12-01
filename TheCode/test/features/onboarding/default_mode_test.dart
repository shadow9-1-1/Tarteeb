import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/onboarding/application/default_mode_view_model.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/default_mode_repository.dart';

void main() {
  late MemoryDefaultModeRepository repository;
  late DefaultModeViewModel model;
  Future<void> settle() => Future<void>.delayed(Duration.zero);
  setUp(() {
    repository = MemoryDefaultModeRepository();
    model = DefaultModeViewModel(repository);
  });
  tearDown(() async {
    model.dispose();
    await repository.sessions.close();
  });
  Future<void> signIn() async {
    repository.changeOwner('alice');
    await settle();
  }

  test(
    'requires an explicit single choice and persists only the last selection',
    () async {
      expect(repository.reads, 0);
      await signIn();
      expect(model.state.selected, isNull);
      await model.save();
      expect(model.state.message, contains('Choose Campus or Personal'));
      expect(repository.writes, 0);
      model.choose(TaskMode.campus);
      model.choose(TaskMode.personal);
      await model.save();
      expect(model.state.ready, isTrue);
      expect(repository.modes, {'alice': TaskMode.personal});
      model.choose(TaskMode.campus);
      await model.save();
      expect(repository.writes, 1);
    },
  );
  test(
    'saved profile loads without replacing it with a device draft',
    () async {
      repository.modes['alice'] = TaskMode.personal;
      await signIn();
      expect(model.state.ready, isTrue);
      expect(model.state.selected, TaskMode.personal);
      expect(repository.writes, 0);
    },
  );
  test('pending save blocks double submit and selection changes', () async {
    await signIn();
    repository.writeGate = Completer<void>();
    model.choose(TaskMode.campus);
    final save = model.save();
    model.choose(TaskMode.personal);
    await model.save();
    expect(repository.writes, 1);
    expect(model.state.selected, TaskMode.campus);
    repository.writeGate!.complete();
    await save;
    expect(model.state.ready, isTrue);
  });
  test('failed save retains choice; uncertain commit retry keeps first committed choice', () async {
    await signIn();
    repository.failWrite = repository.commitBeforeFailure = true;
    model.choose(TaskMode.personal);
    await model.save();
    expect(model.state.status, DefaultModeStatus.choosing);
    expect(model.state.selected, TaskMode.personal);
    expect(model.state.message, isNot(contains('Synthetic')));
    repository.failWrite = false;
    model.choose(TaskMode.campus);
    await model.save();
    expect(model.state.selected, TaskMode.personal);
    expect(repository.modes['alice'], TaskMode.personal);
  });
  test('load failure blocks saving until explicit retry', () async {
    repository.failRead = true;
    await signIn();
    expect(model.state.status, DefaultModeStatus.loadFailed);
    model.choose(TaskMode.personal);
    await model.save();
    expect(repository.writes, 0);
    repository.failRead = false;
    await model.load();
    expect(model.state.status, DefaultModeStatus.choosing);
  });
  test(
    'account change clears choice and ignores late write response',
    () async {
      await signIn();
      repository.writeGate = Completer<void>();
      model.choose(TaskMode.personal);
      final pending = model.save();
      repository.changeOwner(null);
      expect(model.state.selected, isNull);
      repository.modes['bob'] = TaskMode.campus;
      repository.changeOwner('bob');
      await settle();
      repository.writeGate!.complete();
      await pending;
      expect(model.state.selected, TaskMode.campus);
      expect(model.state.ready, isTrue);
      expect(repository.modes.containsKey('alice'), isFalse);
    },
  );
  test(
    'account change ignores stale read and disposal ignores pending response',
    () async {
      repository.readGate = Completer<void>();
      repository.changeOwner('alice');
      repository.changeOwner(null);
      repository.readGate!.complete();
      await settle();
      expect(model.state.status, DefaultModeStatus.signedOut);
      repository.readGate = Completer<void>();
      repository.changeOwner('bob');
      model.dispose();
      repository.readGate!.complete();
      await settle();
      expect(model.state.status, DefaultModeStatus.loading);
    },
  );
  test('profile codec accepts legacy absence and strictly validates completion marker', () {
    final time = DateTime.utc(2026);
    final profile = UserDocument(
      metadata: DocumentMetadata(
        id: 'alice',
        ownerId: 'alice',
        createdAt: time,
        updatedAt: time,
      ),
      displayName: 'Alice',
      timeZone: 'UTC',
    );
    final data = DocumentCodecs.users.toFirestore(profile);
    expect(
      DocumentCodecs.users
          .fromFirestore('alice', 'alice', data)
          .defaultModeSelected,
      isFalse,
    );
    for (final invalid in [null, 'true', 1]) {
      expect(
        () => DocumentCodecs.users.fromFirestore('alice', 'alice', {
          ...data,
          'defaultModeSelected': invalid,
        }),
        throwsFormatException,
      );
    }
    final decoded = DocumentCodecs.users.fromFirestore('alice', 'alice', {
      ...data,
      'defaultModeSelected': true,
      'defaultMode': 'personal',
    });
    expect(decoded.defaultModeSelected, isTrue);
    expect(decoded.defaultMode, TaskMode.personal);
    expect(
      DocumentCodecs.users.toFirestore(decoded)['defaultModeSelected'],
      true,
    );
  });
}
