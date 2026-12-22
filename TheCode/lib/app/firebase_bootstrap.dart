import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../core/firebase/firebase_clients.dart';
import 'config/firebase_config.dart';

Future<FirebaseClients?> initializeFirebase(FirebaseConfig config) async {
  if (config.mode == FirebaseMode.disabled) return null;
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    throw const FormatException(
      'Firebase is currently configured for Android only.',
    );
  }
  final emulator = config.mode == FirebaseMode.emulator;
  if (emulator && !kDebugMode) {
    throw const FormatException('Firebase emulators require a debug build.');
  }
  // FlutterFire's Firestore platform factory looks up the default app even
  // when creating a named delegate. It needs the same selected options, but
  // product code only receives the isolated named clients below.
  await Firebase.initializeApp(
    name: '[DEFAULT]',
    options: config.options,
    demoProjectId: emulator ? FirebaseConfig.emulatorProjectId : null,
  );
  // Named apps isolate live and emulator sessions and avoid native defaults.
  final app = await Firebase.initializeApp(
    name: 'tarteeb-${config.environment.name}-${config.mode.name}',
    options: config.options,
    demoProjectId: emulator ? FirebaseConfig.emulatorProjectId : null,
  );
  final auth = FirebaseAuth.instanceFor(app: app);
  final firestore = FirebaseFirestore.instanceFor(app: app);
  if (emulator) {
    await auth.useAuthEmulator(config.host, 9099, automaticHostMapping: false);
    firestore.settings = const Settings(persistenceEnabled: false);
    firestore.useFirestoreEmulator(
      config.host,
      8085,
      automaticHostMapping: false,
    );
  }
  final endpoint = emulator
      ? Uri.http(
          '${config.host}:5001',
          '/${FirebaseConfig.emulatorProjectId}/us-central1/courseMaterial',
        )
      : Uri.https(
          'us-central1-${config.options!.projectId}.cloudfunctions.net',
          '/courseMaterial',
        );
  return FirebaseClients(
    app: app,
    auth: auth,
    firestore: firestore,
    courseMaterialEndpoint: endpoint,
  );
}
