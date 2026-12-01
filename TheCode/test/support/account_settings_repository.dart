import 'dart:async';

import 'package:tarteeb/features/shared/registration/domain/registration_repository.dart';
import 'package:tarteeb/features/shared/settings/domain/account_settings_repository.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/settings/domain/profile_preferences.dart';

class MemoryAccountSettingsRepository implements AccountSettingsRepository {
  MemoryAccountSettingsRepository({this.accounts});
  final RegistrationRepository? accounts;
  String? owner;
  final sessions = StreamController<String?>.broadcast(sync: true);
  final profiles = <String, Map<String, Object?>>{};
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
  Future<AppSettings> read() async {
    final captured = ownerId!;
    reads++;
    final fields = {...?profiles[captured]};
    await readGate?.future;
    if (failRead || captured != ownerId) {
      throw StateError('Synthetic read failure');
    }
    return ProfilePreferences.fromFields(fields);
  }

  @override
  Future<AppSettings> update(PreferencesPatch patch) async {
    final captured = ownerId!;
    final changes = patch.toFields();
    writes++;
    await writeGate?.future;
    if (captured != ownerId) throw StateError('Session changed');
    final merged = {...?profiles[captured], ...changes};
    if (commitBeforeFailure) profiles[captured] = merged;
    if (failWrite) throw StateError('Synthetic write failure');
    profiles[captured] = merged;
    return ProfilePreferences.fromFields(merged);
  }
}
