import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../domain/data_export_repository.dart';

Future<ExportResult> saveExport(Uint8List bytes) async {
  final destination = await FilePicker.saveFile(
    fileName: 'tarteeb-${DateTime.now().toUtc().millisecondsSinceEpoch}.json',
    mimeType: 'application/json',
    bytes: bytes,
  );
  // The default web implementation triggers a download and returns null.
  if (kIsWeb) return ExportResult.downloadRequested;
  return destination == null ? ExportResult.cancelled : ExportResult.saved;
}
