import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../application/language_view_model.dart';
import '../domain/language_repository.dart';

class LanguageScope extends InheritedWidget {
  const LanguageScope({
    required this.model,
    required this.state,
    required super.child,
    super.key,
  });
  final LanguageViewModel model;
  final LanguageState state;

  @override
  bool updateShouldNotify(LanguageScope oldWidget) =>
      oldWidget.state != state || oldWidget.model != model;
}

/// Both language names remain recognizable even after an accidental switch.
class LanguageMenu extends StatelessWidget {
  const LanguageMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LanguageScope>();
    if (scope == null) return const SizedBox.shrink();
    final state = scope.state;
    final problem = switch (state.status) {
      LanguageStatus.readFailed => context.tr('Could not load the language.'),
      LanguageStatus.writeFailed => context.tr(
        'Could not save the language. Please try again.',
      ),
      _ => null,
    };
    if (state.busy) {
      return SizedBox.square(
        dimension: 48,
        child: Center(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: context.tr(
                state.status == LanguageStatus.saving
                    ? 'Saving language'
                    : 'Language',
              ),
            ),
          ),
        ),
      );
    }
    return PopupMenuButton<AppLanguage>(
      tooltip: context.tr('Language'),
      icon: Icon(
        problem == null ? Icons.language : Icons.error_outline,
        color: problem == null ? null : Theme.of(context).colorScheme.error,
        semanticLabel: problem,
      ),
      onSelected: (language) {
        if (!context.mounted || scope.state != scope.model.state) return;
        scope.model.select(language);
      },
      itemBuilder: (context) => [
        if (problem != null)
          PopupMenuItem(enabled: false, child: Text(problem)),
        for (final language in AppLanguage.values)
          CheckedPopupMenuItem(
            checked: state.language == language,
            value: language,
            child: Text(switch (language) {
              AppLanguage.system => context.tr('System language'),
              AppLanguage.en => englishLanguageName,
              AppLanguage.ar => arabicLanguageName,
            }),
          ),
      ],
    );
  }
}
