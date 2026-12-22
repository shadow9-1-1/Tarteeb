import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../../shared/planning/domain/planning_document.dart'
    show validateDocumentId;

const maxCourseFileBytes = 5 * 1024 * 1024;
const courseFileTypes = {
  'pdf': 'application/pdf',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
};

enum FileProblem implements Exception {
  size,
  format,
  name,
  access,
  missing,
  conflict,
  transfer,
  picker,
  save,
}

void checkFileSize(int size) {
  if (size <= 0 || size > maxCourseFileBytes) throw FileProblem.size;
}

String courseFileType(String name) {
  final dot = name.lastIndexOf('.');
  if (name.length > 120 ||
      name.trim() != name ||
      dot < 1 ||
      RegExp(r'[/\\:\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(name)) {
    throw FileProblem.name;
  }
  return courseFileTypes[name.substring(dot + 1).toLowerCase()] ??
      (throw FileProblem.format);
}

void checkCourseBytes(String type, Uint8List bytes) {
  checkFileSize(bytes.length);
  bool matches(int start, List<int> signature) {
    if (start < 0 || start + signature.length > bytes.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[start + i] != signature[i]) return false;
    }
    return true;
  }

  final valid = switch (type) {
    'application/pdf' =>
      matches(0, const [37, 80, 68, 70, 45]) &&
          latin1
              .decode(bytes.sublist(max(0, bytes.length - 1024)))
              .trimRight()
              .endsWith('%%EOF'),
    'image/jpeg' =>
      bytes.length > 5 &&
          matches(0, const [255, 216, 255]) &&
          matches(bytes.length - 2, const [255, 217]),
    'image/png' =>
      bytes.length >= 45 &&
          matches(0, const [137, 80, 78, 71, 13, 10, 26, 10]) &&
          matches(bytes.length - 12, const [
            0,
            0,
            0,
            0,
            73,
            69,
            78,
            68,
            174,
            66,
            96,
            130,
          ]),
    _ => false,
  };
  if (!valid) throw FileProblem.format;
}

/// Stops as soon as the real size exceeds the limit, even for a provider
/// reporting an unknown or incorrect length.
Future<Uint8List> readCourseBytes(Stream<List<int>> source) async {
  final buffer = BytesBuilder(copy: false);
  await for (final chunk in source) {
    if (buffer.length + chunk.length > maxCourseFileBytes) {
      throw FileProblem.size;
    }
    buffer.add(chunk);
  }
  checkFileSize(buffer.length);
  return buffer.takeBytes();
}

class SelectedFile {
  SelectedFile(this.name, this.bytes) : type = courseFileType(name) {
    checkCourseBytes(type, bytes);
  }
  final String name, type;
  final Uint8List bytes;
}

class CourseFile {
  CourseFile({
    required this.id,
    required this.courseId,
    required this.ownerId,
    required this.name,
    required this.type,
    required this.size,
    required this.createdAt,
  }) {
    validateDocumentId(ownerId);
    validateDocumentId(courseId);
    if (!RegExp(r'^[a-zA-Z0-9]{20}$').hasMatch(id) ||
        courseFileType(name) != type) {
      throw FileProblem.format;
    }
    checkFileSize(size);
  }
  final String id, courseId, ownerId, name, type;
  final int size;
  final DateTime createdAt;
}

abstract interface class CourseFileRepository {
  String get ownerId;
  bool get isCurrent;
  String newId();
  Future<List<CourseFile>> list(String courseId);
  Future<void> upload(String courseId, String id, SelectedFile file);
  Future<Uint8List> download(CourseFile file);
  Future<void> remove(CourseFile file);
}

abstract interface class CourseFilePicker {
  Future<SelectedFile?> pick();
  Future<bool> save(CourseFile file, Uint8List bytes);
}
