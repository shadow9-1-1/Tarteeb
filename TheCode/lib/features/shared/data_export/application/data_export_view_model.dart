import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/repository_failure.dart';
import '../domain/data_export_repository.dart';

final dataExportRepositoryProvider =
    Provider.autoDispose<DataExportRepository?>((ref) => null);
final saveExportProvider = Provider<SaveExport>(
  (ref) => throw StateError('No export destination.'),
);
final dataExportViewModelProvider =
    NotifierProvider.autoDispose<DataExportViewModel, DataExportState>(
      DataExportViewModel.new,
    );

enum ExportStatus {
  idle,
  preparing,
  ready,
  saving,
  saved,
  downloadRequested,
  cancelled,
  readFailed,
  saveFailed,
}

class DataExportState {
  const DataExportState(this.status, [this.failure]);
  final ExportStatus status;
  final RepositoryFailure? failure;
}

class DataExportViewModel extends Notifier<DataExportState> {
  int _generation = 0;
  // Keep the payload out of observable provider state and diagnostic output.
  Uint8List? _bytes;

  @override
  DataExportState build() {
    ref.watch(dataExportRepositoryProvider);
    ref.onDispose(_discard);
    return const DataExportState(ExportStatus.idle);
  }

  void _discard() {
    _generation++;
    _bytes = null;
  }

  void cancel() {
    if (state.status == ExportStatus.saving) return;
    _discard();
    state = const DataExportState(ExportStatus.cancelled);
  }

  bool _current(DataExportRepository? repository) {
    if (repository?.isCurrent == true) return true;
    _discard();
    state = const DataExportState(
      ExportStatus.readFailed,
      RepositoryFailure(FailureKind.unauthenticated),
    );
    return false;
  }

  Future<void> prepare() async {
    if (state.status == ExportStatus.preparing ||
        state.status == ExportStatus.ready ||
        state.status == ExportStatus.saving) {
      return;
    }
    final repository = ref.read(dataExportRepositoryProvider);
    if (!_current(repository)) return;
    final generation = ++_generation;
    state = const DataExportState(ExportStatus.preparing);
    try {
      final bytes = await repository!.prepare(
        cancelled: () => generation != _generation,
      );
      if (generation != _generation || !_current(repository)) return;
      if (bytes.isEmpty) throw const FormatException('Empty export.');
      _bytes = bytes;
      state = const DataExportState(ExportStatus.ready);
    } catch (error) {
      if (generation != _generation) return;
      state = DataExportState(
        ExportStatus.readFailed,
        RepositoryFailure.from(error),
      );
    }
  }

  Future<void> save() async {
    if (state.status != ExportStatus.ready) return;
    final repository = ref.read(dataExportRepositoryProvider);
    if (!_current(repository)) return;
    final generation = _generation;
    final bytes = _bytes!;
    _bytes = null;
    state = const DataExportState(ExportStatus.saving);
    try {
      final result = await ref.read(saveExportProvider)(bytes);
      if (generation != _generation || !_current(repository)) return;
      state = DataExportState(switch (result) {
        ExportResult.saved => ExportStatus.saved,
        ExportResult.downloadRequested => ExportStatus.downloadRequested,
        ExportResult.cancelled => ExportStatus.cancelled,
      });
    } catch (_) {
      if (generation != _generation) return;
      state = const DataExportState(ExportStatus.saveFailed);
    }
  }
}
