import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/repository_async.dart';
import '../domain/course_file.dart';

final courseFileRepositoryProvider = Provider<CourseFileRepository?>(
  (ref) => null,
);
final courseFilePickerProvider = Provider<CourseFilePicker>(
  (ref) => throw StateError('File picker unavailable.'),
);

final courseFilesProvider = FutureProvider.autoDispose
    .family<List<CourseFile>, String>(
      (ref, courseId) =>
          ref.watch(courseFileRepositoryProvider)!.list(courseId),
      retry: manualRepositoryRetry,
    );

enum FileAction {
  idle,
  picking,
  review,
  uploading,
  uploaded,
  downloading,
  saved,
  removing,
  removed,
  cancelled,
  failed,
}

class CourseFileState {
  const CourseFileState(this.action, {this.name, this.size, this.problem});
  final FileAction action;
  final String? name;
  final int? size;
  final FileProblem? problem;
  bool get busy => switch (action) {
    FileAction.picking ||
    FileAction.uploading ||
    FileAction.downloading ||
    FileAction.removing => true,
    _ => false,
  };
}

final courseFileViewModelProvider = NotifierProvider.autoDispose
    .family<CourseFileViewModel, CourseFileState, String>(
      CourseFileViewModel.new,
    );

class CourseFileViewModel extends Notifier<CourseFileState> {
  CourseFileViewModel(this.courseId);
  final String courseId;
  SelectedFile? _draft;
  String? _id;
  int _generation = 0;

  @override
  CourseFileState build() {
    ref.watch(courseFileRepositoryProvider);
    ref.onDispose(() {
      _generation++;
      _clear();
    });
    return const CourseFileState(FileAction.idle);
  }

  void _clear() {
    _draft = null;
    _id = null;
  }

  void cancel() {
    if (state.busy) return;
    _clear();
    state = const CourseFileState(FileAction.idle);
  }

  void _set(FileAction action, [FileProblem? problem]) {
    state = CourseFileState(
      action,
      name: _draft?.name,
      size: _draft?.bytes.length,
      problem: problem,
    );
  }

  Future<void> pick() => _run(FileAction.picking, (repository, current) async {
    final file = await ref.read(courseFilePickerProvider).pick();
    if (!current()) return FileAction.cancelled;
    if (file == null) return FileAction.cancelled;
    _id = repository.newId();
    _draft = file;
    return FileAction.review;
  });

  Future<void> upload() async {
    final file = _draft;
    if (file == null) return;
    await _run(FileAction.uploading, (repository, current) async {
      await repository.upload(courseId, _id!, file);
      return FileAction.uploaded;
    });
  }

  Future<void> download(CourseFile file) => _run(FileAction.downloading, (
    repository,
    current,
  ) async {
    _checkFile(repository, file);
    final bytes = await repository.download(file);
    if (!current()) return FileAction.cancelled;
    try {
      final saved = await ref.read(courseFilePickerProvider).save(file, bytes);
      return saved ? FileAction.saved : FileAction.cancelled;
    } catch (_) {
      throw FileProblem.save;
    }
  });

  Future<void> remove(CourseFile file) =>
      _run(FileAction.removing, (repository, current) async {
        _checkFile(repository, file);
        await repository.remove(file);
        return FileAction.removed;
      });

  void _checkFile(CourseFileRepository repository, CourseFile file) {
    if (file.ownerId != repository.ownerId || file.courseId != courseId) {
      throw FileProblem.access;
    }
  }

  Future<void> _run(
    FileAction action,
    Future<FileAction> Function(
      CourseFileRepository repository,
      bool Function() current,
    )
    operation,
  ) async {
    if (state.busy || (_draft != null && action != FileAction.uploading)) {
      return;
    }
    final repository = ref.read(courseFileRepositoryProvider);
    final generation = _generation;
    bool current() =>
        generation == _generation && repository?.isCurrent == true;
    _set(action);
    try {
      if (!current()) throw FileProblem.access;
      final result = await operation(repository!, current);
      if (!current()) throw FileProblem.access;
      if (result == FileAction.uploaded || result == FileAction.removed) {
        _clear();
        ref.invalidate(courseFilesProvider(courseId));
      }
      _set(result);
    } catch (error) {
      if (generation != _generation) return;
      final problem = !current()
          ? FileProblem.access
          : error is FileProblem
          ? error
          : action == FileAction.picking
          ? FileProblem.picker
          : FileProblem.transfer;
      // Keep the same ID for retries when the server acknowledgement was lost.
      if (problem != FileProblem.transfer) _clear();
      _set(FileAction.failed, problem);
    }
  }
}
