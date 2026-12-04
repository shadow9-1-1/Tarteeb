import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/dashboard/presentation/mode_dashboard_screen.dart';
import '../../shared/tasks/domain/task_mode.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/repository_error.dart';
import '../../../core/widgets/app_loader.dart';
import '../application/personal_providers.dart';
import 'personal_widgets.dart';
import 'personal_task_planner_screen.dart';

class PersonalPlannerScreen extends ConsumerWidget {
  const PersonalPlannerScreen({this.section = 'planner', super.key});
  final String section;

  @override
  Widget build(BuildContext context, WidgetRef ref) => section == 'planner'
      ? const PersonalTaskPlannerScreen()
      : ref.watch(liveDashboardEnabledProvider)
      ? ModeDashboardScreen(mode: TaskMode.personal, section: section)
      : SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.page),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: () => context.go('/personal'),
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Personal dashboard'),
                      ),
                    ),
                    Semantics(
                      header: true,
                      child: Text(
                        'Your daily planner',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ref
                        .watch(personalDataProvider)
                        .when(
                          skipLoadingOnRefresh: false,
                          loading: () =>
                              const AppLoader(label: 'Loading your plan'),
                          error: (error, _) => RepositoryError(
                            error: error,
                            fallback: 'Your plan could not be loaded. Please try again.',
                            retryLabel: 'Retry',
                            onRetry: () => ref.invalidate(personalDataProvider),
                          ),
                          data: (day) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(day.dayLabel),
                              const SizedBox(height: AppSpacing.lg),
                              if (day.plan.isEmpty)
                                const AppEmptyState(
                                  title: 'Room for what matters',
                                  message: 'Your planned activities will appear here.',
                                  icon: Icons.event_available_outlined,
                                ),
                              for (final block in day.plan)
                                PersonalPlanCard(block: block),
                            ],
                          ),
                        ),
                    const Text(
                      'Read-only preview · No calendar is connected or reminders scheduled.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
}
