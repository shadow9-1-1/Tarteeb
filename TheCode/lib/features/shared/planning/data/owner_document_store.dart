import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../tasks/domain/task_mode.dart';
import 'document_codec.dart';
import 'planning_document.dart';

/// Session-bound persistence boundary. Never accepts a destination owner/path.
/// Recreate after any account change. Server rules remain the authority.
final class OwnerDocumentStore {
  OwnerDocumentStore({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
  }) : _auth = auth,
       _firestore = firestore,
       ownerId =
           auth.currentUser?.uid ??
           (throw StateError('Authentication required.')) {
    if (auth.app.name != firestore.app.name) {
      throw StateError('Firebase app mismatch.');
    }
    validateDocumentId(ownerId);
  }
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final String ownerId;

  void _checkSession() {
    if (_auth.currentUser?.uid != ownerId) {
      throw StateError('Authentication session changed.');
    }
  }

  DocumentMetadata newMetadata({bool profile = false}) {
    _checkSession();
    return DocumentMetadata(
      id: profile ? ownerId : _firestore.collection('users').doc().id,
      ownerId: ownerId,
    );
  }

  DocumentReference<Map<String, dynamic>> _reference(
    DocumentKind kind,
    String id,
  ) {
    _checkSession();
    validateDocumentId(id);
    if (kind == DocumentKind.user && id != ownerId) {
      throw StateError('Profile owner mismatch.');
    }
    return _firestore.doc(
      kind == DocumentKind.user
          ? 'users/$ownerId'
          : 'users/$ownerId/${kind.collection}/$id',
    );
  }

  Future<T?> read<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    String id,
  ) async {
    final snapshot = await _reference(codec.kind, id).get();
    _checkSession();
    return snapshot.exists ? codec.fromSnapshot(snapshot, null) : null;
  }

  Future<List<T>> list<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    TaskMode mode,
  ) async {
    _checkSession();
    if (codec.kind == DocumentKind.user) {
      throw ArgumentError('Read the profile by ID.');
    }
    final query = _firestore
        .collection('users/$ownerId/${codec.kind.collection}')
        .where('mode', isEqualTo: mode.name)
        .where('archived', isEqualTo: false)
        .withConverter<T>(
          fromFirestore: codec.fromSnapshot,
          toFirestore: (value, _) => codec.toFirestore(value),
        );
    final snapshot = await query.get();
    _checkSession();
    return List.unmodifiable(snapshot.docs.map((doc) => doc.data()));
  }

  Future<void> create<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document,
  ) => _write(codec, document, create: true);

  Future<void> update<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document,
  ) => _write(codec, document, create: false);

  Future<void> _write<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document, {
    required bool create,
  }) async {
    _checkSession();
    if (document.metadata.ownerId != ownerId || document.kind != codec.kind) {
      throw StateError('Document owner or kind mismatch.');
    }
    final reference = _reference(codec.kind, document.metadata.id);
    // Return local rejections without queuing writes. Throwing them inside a
    // FlutterFire transaction can race the native error channel and lose their
    // type/message behind an unrelated "unknown" FirebaseException.
    final rejection = await _firestore.runTransaction<StateError?>((
      transaction,
    ) async {
      if (_auth.currentUser?.uid != ownerId) {
        return StateError('Authentication session changed.');
      }
      final current = await transaction.get(reference);
      if (create == current.exists) {
        return StateError(
          create ? 'Document already exists.' : 'Document not found.',
        );
      }
      if (current.exists) {
        final T existing;
        try {
          existing = codec.fromSnapshot(current, null);
        } on FormatException {
          return StateError('Stored document does not match this schema.');
        }
        if (existing.mode != document.mode ||
            existing.metadata.createdAt != document.metadata.createdAt) {
          return StateError('Mode and creation time are immutable.');
        }
      }
      for (final link in document.links) {
        if (_auth.currentUser?.uid != ownerId) {
          return StateError('Authentication session changed.');
        }
        final target = await transaction.get(_reference(link.kind, link.id));
        final data = target.data();
        if (data == null ||
            data['ownerId'] != ownerId ||
            data['mode'] != document.mode?.name) {
          return StateError('Link must exist in the same owner and mode.');
        }
      }
      if (_auth.currentUser?.uid != ownerId) {
        return StateError('Authentication session changed.');
      }
      final data = codec.toFirestore(document);
      data['createdAt'] = create
          ? FieldValue.serverTimestamp()
          : current.data()!['createdAt'];
      data['updatedAt'] = FieldValue.serverTimestamp();
      transaction.set(reference, data);
      return null;
    });
    if (rejection != null) throw rejection;
    _checkSession();
  }
}
