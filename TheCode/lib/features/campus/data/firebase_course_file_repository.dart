import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import '../../../core/firebase/firebase_clients.dart';
import '../../../core/firebase/repository_error_mapping.dart';
import '../../shared/planning/data/owner_document_store.dart';
import '../../shared/planning/domain/planning_document.dart'
    show validateDocumentId;
import '../domain/course_file.dart';

class FirebaseCourseFileRepository implements CourseFileRepository {
  FirebaseCourseFileRepository(this.clients, bool Function() current)
    : store = OwnerDocumentStore(
        auth: clients.auth,
        firestore: clients.firestore,
        sessionIsCurrent: current,
      );

  final OwnerDocumentStore store;
  final FirebaseClients clients;
  @override
  String get ownerId => store.ownerId;
  @override
  bool get isCurrent => store.isSessionCurrent;
  @override
  String newId() => store.newMetadata().id;

  @override
  Future<List<CourseFile>> list(String courseId) async {
    try {
      final files = await store.listCourseFiles(
        courseId,
        (id, data) => CourseFile(
          id: id,
          ownerId: ownerId,
          courseId: courseId,
          name: data['name'] as String,
          type: data['type'] as String,
          size: data['size'] as int,
          createdAt: (data['createdAt'] as Timestamp).toDate(),
        ),
      );
      return files.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (error) {
      throw mapRepositoryError(error);
    }
  }

  @override
  Future<void> upload(String courseId, String id, SelectedFile file) async {
    checkCourseBytes(file.type, file.bytes);
    await _transfer('POST', courseId, id, source: file);
  }

  @override
  Future<Uint8List> download(CourseFile file) async {
    if (ownerId != file.ownerId) throw FileProblem.access;
    final bytes = await _transfer('GET', file.courseId, file.id);
    if (bytes.length != file.size) throw FileProblem.conflict;
    checkCourseBytes(file.type, bytes);
    return bytes;
  }

  @override
  Future<void> remove(CourseFile file) async {
    if (ownerId != file.ownerId) throw FileProblem.access;
    await _transfer('DELETE', file.courseId, file.id);
  }

  Future<Uint8List> _transfer(
    String method,
    String courseId,
    String id, {
    SelectedFile? source,
  }) async {
    validateDocumentId(courseId);
    validateDocumentId(id);
    if (!isCurrent) throw FileProblem.access;
    final token = await clients.auth.currentUser?.getIdToken().timeout(
      const Duration(seconds: 15),
    );
    if (token == null || !isCurrent) throw FileProblem.access;
    final request = http.Request(method, clients.courseMaterialEndpoint)
      ..followRedirects = false
      ..headers.addAll({
        'Authorization': 'Bearer $token',
        'X-Course-Id': Uri.encodeComponent(courseId),
        'X-Material-Id': id,
      });
    if (source != null) {
      request.headers['X-File-Name'] = Uri.encodeComponent(source.name);
      request.headers['Content-Type'] = source.type;
      request.bodyBytes = source.bytes;
    }
    final client = http.Client();
    try {
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 65));
      if (!isCurrent) throw FileProblem.access;
      if (response.statusCode != (method == 'GET' ? 200 : 204)) {
        throw switch (response.statusCode) {
          401 || 403 => FileProblem.access,
          404 => FileProblem.missing,
          409 => FileProblem.conflict,
          413 => FileProblem.size,
          400 || 415 => FileProblem.format,
          _ => FileProblem.transfer,
        };
      }
      if (method != 'GET') return Uint8List(0);
      final bytes = await readCourseBytes(response.stream)
          .timeout(const Duration(seconds: 60));
      if (!isCurrent) throw FileProblem.access;
      return bytes;
    } finally {
      client.close();
    }
  }
}
