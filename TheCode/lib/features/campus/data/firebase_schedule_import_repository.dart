import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../../../core/domain/repository_failure.dart';
import '../../shared/planning/data/owner_document_store.dart';
import '../../shared/planning/data/planning_document_store.dart';
import '../domain/university_schedule.dart';
import 'ss_to_ical.dart';

class FirebaseScheduleImportRepository implements ScheduleImportRepository {
  FirebaseScheduleImportRepository(this.store);
  final OwnerDocumentStore store;
  @override
  bool get isCurrent => store.isSessionCurrent;

  @override
  Future<UniversitySchedule?> choose(String term) async {
    if (!isCurrent) throw ScheduleProblem.access;
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['ics'],
      );
      if (file == null) return null;
      try {
        if (file.extension?.toLowerCase() != 'ics') {
          throw ScheduleProblem.unsupported;
        }
        if ((await file.length() ?? 0) > scheduleByteLimit) {
          throw ScheduleProblem.size;
        }
        final buffer = BytesBuilder(copy: false);
        await for (final chunk in file.readAsByteStream()) {
          if (!isCurrent) throw ScheduleProblem.access;
          if (buffer.length + chunk.length > scheduleByteLimit) {
            throw ScheduleProblem.size;
          }
          buffer.add(chunk);
        }
        if (!isCurrent) throw ScheduleProblem.access;
        return SsToIcal.decode(buffer.takeBytes(), store.ownerId, term);
      } finally {
        try {
          await FilePicker.clearTemporaryFiles();
        } catch (_) {
          // OS cache cleanup is best effort.
        }
      }
    } on ScheduleProblem {
      rethrow;
    } catch (_) {
      throw ScheduleProblem.picker;
    }
  }

  @override
  Future<int> save(UniversitySchedule schedule) async {
    if (!isCurrent) throw ScheduleProblem.access;
    try {
      return await store.addCampusSchedule(schedule.courses, schedule.meetings);
    } on StoreRejection catch (e) {
      if (e.failure.kind == FailureKind.conflict) {
        throw ScheduleProblem.conflict;
      }
      throw ScheduleProblem.access;
    }
  }
}
