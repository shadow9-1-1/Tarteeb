import 'dart:typed_data';

abstract interface class DataExportRepository {
  bool get isCurrent;
  Future<Uint8List> prepare({required bool Function() cancelled});
}

enum ExportResult { saved, downloadRequested, cancelled }

typedef SaveExport = Future<ExportResult> Function(Uint8List bytes);
