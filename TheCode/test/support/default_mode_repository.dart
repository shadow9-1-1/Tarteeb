import 'dart:async';

import 'package:tarteeb/features/onboarding/domain/default_mode_repository.dart';
import 'package:tarteeb/features/shared/registration/domain/registration_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

class MemoryDefaultModeRepository implements DefaultModeRepository {
  MemoryDefaultModeRepository({this.accounts});
  final RegistrationRepository? accounts;
  String? owner;
  final sessions = StreamController<String?>.broadcast(sync: true);
  final modes = <String, TaskMode>{};
  Completer<void>? readGate, writeGate;
  bool failRead = false, failWrite = false, commitBeforeFailure = false;
  int reads = 0, writes = 0;
  @override
  String? get ownerId => accounts == null ? owner : accounts!.readyOwnerId;
  @override
  Stream<String?> get sessionChanges =>
      accounts?.sessionChanges ?? sessions.stream;
  void changeOwner(String? value) {
    owner = value;
    sessions.add(value);
  }

  @override
  Future<TaskMode?> read() async {
    final captured = ownerId;
    reads++;
    final result = modes[captured];
    await readGate?.future;
    if (failRead || captured != ownerId) {
      throw StateError('Synthetic read failure');
    }
    return result;
  }

  @override
  Future<TaskMode> select(TaskMode mode) async {
    final captured = ownerId!;
    writes++;
    await writeGate?.future;
    if (captured != ownerId) throw StateError('Session changed');
    if (commitBeforeFailure) modes.putIfAbsent(captured, () => mode);
    if (failWrite) throw StateError('Synthetic write failure');
    return modes.putIfAbsent(captured, () => mode);
  }
}
