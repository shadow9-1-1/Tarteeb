import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/domain/field_validation.dart';
import '../../../../core/domain/repository_failure.dart';
import '../../../../core/firebase/repository_error_mapping.dart';
import '../../planning/data/document_codec.dart';
import '../../planning/data/owner_document_store.dart';
import '../../planning/data/planning_document_store.dart';
import '../../planning/domain/planning_document.dart';
import '../../reminders/domain/reminder.dart';
import '../../settings/domain/profile_preferences.dart';
import '../domain/data_export_repository.dart';

class FirebaseDataExportRepository implements DataExportRepository {
  FirebaseDataExportRepository({
    required this.auth,
    required this.firestore,
    required this.ownerId,
    required this.sessionIsCurrent,
    required this.reminders,
  });

  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  final String ownerId;
  final bool Function() sessionIsCurrent;
  final ReminderRepository reminders;

  @override
  bool get isCurrent => sessionIsCurrent() && auth.currentUser?.uid == ownerId;

  @override
  Future<Uint8List> prepare({required bool Function() cancelled}) async {
    bool active() => !cancelled() && isCurrent;
    void check() {
      if (!active()) throw const RepositoryFailure(FailureKind.unauthenticated);
    }

    try {
      check();
      final store = OwnerDocumentStore(
        auth: auth,
        firestore: firestore,
        sessionIsCurrent: active,
      );
      final profile = await store
          .read(DocumentCodecs.users, ownerId)
          .timeout(const Duration(seconds: 20));
      if (profile == null) throw const RepositoryFailure(FailureKind.notFound);
      final collections = <String, List<Map<String, dynamic>>>{};
      for (final codec in DocumentCodecs.all) {
        if (codec.kind == DocumentKind.user) continue;
        final records = await store.listForExport(codec);
        final rows = collections[codec.kind.collection] = [];
        for (final record in records) {
          final id = record.metadata.id;
          rows.add({
            'id': id,
            ...codec.toJson(record),
            if (record is CourseDocument && !record.archived)
              'materials': await store.listCourseFiles(
                id,
                (fileId, data) => {
                  'id': fileId,
                  for (final field in ['name', 'type', 'size'])
                    field: data[field],
                  'createdAt': (data['createdAt'] as Timestamp)
                      .toDate()
                      .toUtc()
                      .toIso8601String(),
                },
              ),
            if (record is HabitDocument)
              'completions': await store.listHabitCompletions(
                id,
                (date, data) => completionJson(ownerId, id, date, data),
              ),
          });
        }
      }
      check();
      final local = await reminders
          .read(ownerId)
          .timeout(const Duration(seconds: 20));
      check();
      final bytes = JsonUtf8Encoder().convert({
        'formatVersion': 1,
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        'email': auth.currentUser!.email,
        'profile': {'id': ownerId, ...DocumentCodecs.users.toJson(profile)},
        ...collections,
        'deviceReminders': [
          for (final reminder in local)
            if (reminder.owner == ownerId && !reminder.removed)
              {
                'source': reminder.source.toJson(),
                'leadMinutes': reminder.leadMinutes,
                'minuteOfDay': reminder.minuteOfDay,
              },
        ],
      });
      return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    } catch (error) {
      throw mapRepositoryError(error is StoreRejection ? error.failure : error);
    }
  }
}

/// Completions live below habits and aren't ordinary planning documents.
Map<String, dynamic> completionJson(
  String ownerId,
  String habitId,
  String date,
  Map<String, dynamic> data,
) {
  final zone = data['timeZone'];
  final created = data['createdAt'];
  final updated = data['updatedAt'];
  if (data.length != 9 ||
      data['schemaVersion'] is! int ||
      data['schemaVersion'] != 1 ||
      data['ownerId'] != ownerId ||
      data['habitId'] != habitId ||
      data['mode'] != 'personal' ||
      data['date'] != date ||
      validateDate(date, required: true) != null ||
      data['completed'] is! bool ||
      zone is! String ||
      !ProfilePreferences.validTimeZone(zone) ||
      created is! Timestamp ||
      updated is! Timestamp ||
      created.compareTo(updated) > 0) {
    throw const FormatException('Invalid habit completion.');
  }
  return {
    'id': date,
    ...data,
    'createdAt': created.toDate().toUtc().toIso8601String(),
    'updatedAt': updated.toDate().toUtc().toIso8601String(),
  };
}
