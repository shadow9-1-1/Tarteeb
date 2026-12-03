import 'dart:async';

import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';

class MemoryFocusTimers implements FocusTimerRepository {
  final records = <String, FocusTimer>{};
  bool failRead = false, failWrite = false;
  Completer<void>? readGate, writeGate;
  int writes = 0;
  @override
  Future<FocusTimer?> read(String owner) async {
    await readGate?.future;
    if (failRead) throw StateError('Read failure');
    return records[owner];
  }

  @override
  Future<void> save(FocusTimer timer) async {
    writes++;
    await writeGate?.future;
    if (failWrite) throw StateError('Write failure');
    records[timer.owner] = timer;
  }

  @override
  Future<void> clear(String owner) async {
    if (failWrite) throw StateError('Clear failure');
    records.remove(owner);
  }
}
