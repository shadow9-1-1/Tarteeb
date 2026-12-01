import 'dart:async';

class ControlledResetSender {
  final emails = <String>[];
  Completer<void>? gate;
  Object? error;

  Future<void> send(String email) async {
    emails.add(email);
    await gate?.future;
    if (error != null) throw error!;
  }
}
