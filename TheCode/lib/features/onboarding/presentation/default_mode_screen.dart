import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/planner_background.dart';
import '../application/default_mode_view_model.dart';

class DefaultModeScreen extends StatelessWidget {
  const DefaultModeScreen({
    required this.model,
    required this.onSignOut,
    super.key,
  });
  final DefaultModeViewModel model;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => StreamBuilder<DefaultModeState>(
    stream: model.changes,
    initialData: model.state,
    builder: (context, _) {
      final state = model.state;
      return Scaffold(
        body: PlannerBackground(
          child: Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (state.message == null)
                      const CircularProgressIndicator()
                    else ...[
                      Text(
                        context.tr(state.message!),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: state.status == DefaultModeStatus.choosing
                            ? model.save
                            : model.load,
                        child: Text(context.tr("Retry")),
                      ),
                      TextButton(
                        onPressed: onSignOut,
                        child: Text(context.tr("Sign out")),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
