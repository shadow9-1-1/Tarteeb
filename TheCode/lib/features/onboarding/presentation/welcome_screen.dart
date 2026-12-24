import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/planner_background.dart';
import '../../shared/settings/presentation/language_menu.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    required this.onStart,
    required this.onRegister,
    required this.onSignIn,
    this.accountsEnabled = false,
    super.key,
  });
  final VoidCallback onStart;
  final VoidCallback onRegister;
  final VoidCallback onSignIn;
  final bool accountsEnabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      body: PlannerBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final wide =
                        box.maxWidth >= 800 && box.maxWidth > box.maxHeight;
                    final hero = Image.asset(
                      'assets/branding/planner.png',
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    );
                    final intro = ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              context.tr("Task Management &\nTo-Do List"),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 18),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                              ),
                              child: Text(
                                context.tr(
                                  "Organize your tasks, track your projects and plan your day in one place.",
                                ),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium!.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            const SizedBox(height: 36),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x326035e9),
                                    offset: Offset(0, 12),
                                    blurRadius: 24,
                                  ),
                                ],
                              ),
                              child: FilledButton(
                                onPressed: accountsEnabled
                                    ? onRegister
                                    : onStart,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(54),
                                ),
                                child: Row(
                                  children: [
                                    const SizedBox(width: 24),
                                    Expanded(
                                      child: Text(
                                        context.tr("Let’s Start"),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 24,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (accountsEnabled)
                              TextButton(
                                onPressed: onSignIn,
                                child: Text(context.tr("Sign in")),
                              ),
                          ],
                        ),
                      ),
                    );
                    if (wide) {
                      return Center(
                        child: SingleChildScrollView(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: box.maxWidth * .45,
                                height: box.maxHeight * .84,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 42,
                                  ),
                                  child: hero,
                                ),
                              ),
                              Flexible(child: intro),
                            ],
                          ),
                        ),
                      );
                    }
                    return SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            SizedBox(
                              height: (box.maxHeight * .53).clamp(220, 570),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 42,
                                ),
                                child: hero,
                              ),
                            ),
                            intro,
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const PositionedDirectional(
                top: 0,
                end: 8,
                child: LanguageMenu(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
