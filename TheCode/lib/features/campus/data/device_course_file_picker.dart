import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../domain/course_file.dart';

class DeviceCourseFilePicker implements CourseFilePicker {
  const DeviceCourseFilePicker();

  @override
  Future<SelectedFile?> pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: courseFileTypes.keys.toList(),
    );
    if (file == null) return null;
    try {
      courseFileType(file.name);
      final size = await file.length();
      if (size != null) checkFileSize(size);
      final bytes = await readCourseBytes(file.readAsByteStream());
      if (size != null && size != bytes.length) throw FileProblem.picker;
      return SelectedFile(file.name, bytes);
    } finally {
      // Android copies selected documents into the plugin's temporary cache.
      try {
        await FilePicker.clearTemporaryFiles();
      } catch (_) {
        // Cache eviction is best effort and must not obscure validation errors.
      }
    }
  }

  @override
  Future<bool> save(CourseFile file, Uint8List bytes) async =>
      await FilePicker.saveFile(
        fileName: file.name,
        mimeType: file.type,
        bytes: bytes,
      ) !=
      null;
}
