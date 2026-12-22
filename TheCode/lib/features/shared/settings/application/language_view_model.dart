import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../registration/application/registration_view_model.dart';
import '../../registration/domain/registration_repository.dart';
import '../domain/language_repository.dart';

final languageRepositoryProvider = Provider<LanguageRepository?>((ref) => null);
final languageViewModelProvider = Provider((ref) {
  final model = LanguageViewModel(
    ref.watch(languageRepositoryProvider)!,
    ref.watch(registrationRepositoryProvider),
  );
  ref.onDispose(model.dispose);
  return model;
});

enum LanguageStatus { loading, ready, saving, readFailed, writeFailed }

class LanguageState {
  const LanguageState(this.language, this.status);
  final AppLanguage language;
  final LanguageStatus status;
  bool get busy =>
      status == LanguageStatus.loading || status == LanguageStatus.saving;
}

class LanguageViewModel {
  LanguageViewModel(this.repository, this.accounts) {
    _sessions = accounts?.sessionChanges.listen((_) => restore());
    unawaited(restore());
  }

  final LanguageRepository repository;
  final RegistrationRepository? accounts;
  StreamSubscription<String?>? _sessions;
  final _changes = StreamController<LanguageState>.broadcast();
  Stream<LanguageState> get changes => _changes.stream;
  LanguageState _state = const LanguageState(
    AppLanguage.system,
    LanguageStatus.loading,
  );
  LanguageState get state => _state;
  int _generation = 0;
  String? _owner;

  void _emit(AppLanguage language, LanguageStatus status) {
    _state = LanguageState(language, status);
    _changes.add(_state);
  }

  bool _current(int generation) =>
      generation == _generation &&
      _owner == accounts?.readyOwnerId &&
      !_changes.isClosed;

  Future<void> restore() async {
    final generation = ++_generation;
    _owner = accounts?.readyOwnerId;
    _emit(AppLanguage.system, LanguageStatus.loading);
    try {
      final language = await repository
          .read(_owner)
          .timeout(const Duration(seconds: 2));
      if (_current(generation)) _emit(language, LanguageStatus.ready);
    } catch (_) {
      if (_current(generation)) {
        _emit(AppLanguage.system, LanguageStatus.readFailed);
      }
    }
  }

  Future<void> select(AppLanguage language) async {
    if (_state.busy || !_current(_generation)) return;
    final generation = _generation;
    _emit(_state.language, LanguageStatus.saving);
    try {
      await repository.write(_owner, language);
      if (_current(generation)) _emit(language, LanguageStatus.ready);
    } catch (_) {
      if (_current(generation)) {
        _emit(_state.language, LanguageStatus.writeFailed);
      }
    }
  }

  void dispose() {
    _generation++;
    unawaited(_sessions?.cancel());
    unawaited(_changes.close());
  }
}
