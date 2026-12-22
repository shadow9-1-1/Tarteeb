import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Initialized at bootstrap, injected into future data adapters, never widgets.
class FirebaseClients {
  const FirebaseClients({
    required this.app,
    required this.auth,
    required this.firestore,
    required this.courseMaterialEndpoint,
  });

  final FirebaseApp app;
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  final Uri courseMaterialEndpoint;
}

final firebaseClientsProvider = Provider<FirebaseClients>((ref) {
  throw StateError('Firebase is disabled in this build.');
});
