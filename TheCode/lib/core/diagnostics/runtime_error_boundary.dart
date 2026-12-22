import 'dart:ui';

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../domain/repository_failure.dart';
import 'app_diagnostics.dart';

const runtimeRecoveryMessage =
    'Something went wrong. Reopen this screen. If the problem continues, restart the app. Check your last change before trying again.';

/// Keeps only a flag, never an exception, stack, widget tree or user data.
final runtimeErrorVisible = ValueNotifier<bool>(false);

/// Installed once before initialization. Do not chain the default handlers:
/// Flutter's default console output can include arbitrary exception content.
void installRuntimeErrorHandlers() {
  FlutterError.onError = (details) {
    AppDiagnostics.record(
      DiagnosticEvent.framework,
      failure: RepositoryFailure.from(details.exception).kind,
    );
    _showRecovery();
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppDiagnostics.record(
      DiagnosticEvent.unhandledAsync,
      failure: RepositoryFailure.from(error).kind,
    );
    _showRecovery();
    return true;
  };
  ErrorWidget.builder = (_) => ErrorWidget(runtimeRecoveryMessage);
}

void _showRecovery() {
  // Framework failures can happen during build; notify after the frame.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    runtimeErrorVisible.value = true;
  });
  WidgetsBinding.instance.ensureVisualUpdate();
}

class RuntimeErrorSurface extends StatelessWidget {
  const RuntimeErrorSurface({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: runtimeErrorVisible,
    builder: (context, visible, _) => Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (visible)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Material(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(context.tr(runtimeRecoveryMessage)),
                        ),
                      ),
                      TextButton(
                        onPressed: () => runtimeErrorVisible.value = false,
                        child: Text(context.tr("Dismiss")),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
