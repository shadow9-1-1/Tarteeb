import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_error.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../application/goal_providers.dart';
import '../application/personal_today_provider.dart';
import '../domain/personal_goal.dart';
import 'goal_editor_dialog.dart';
import 'goal_progress_view.dart';

class GoalsButton extends StatelessWidget {
  const GoalsButton({super.key});

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => context.go('/personal/goals'),
    icon: const Icon(Icons.flag_outlined),
    label: Text(context.tr("Goals")),
  );
}

class GoalPreview extends ConsumerWidget {
  const GoalPreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(personalGoalsProvider).asData?.value;
    if (goals == null || goals.isEmpty) return const SizedBox.shrink();
    final today = ref.watch(personalTodayProvider);
    final open = goals.where((g) => !g.isComplete).length;
    final first = goals.first;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () => context.go('/personal/goals'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                open == 0
                    ? context.tr("All goals completed")
                    : context.tr("{0} open {1}", [
                        open,
                        context.tr(open == 1 ? 'goal' : 'goals'),
                      ]),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(first.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              Text(context.feedback(first.targetLabel(today))),
              const SizedBox(height: 8),
              GoalProgressView(first.progress),
            ],
          ),
        ),
      ),
    );
  }
}

class PersonalGoalsScreen extends ConsumerStatefulWidget {
  const PersonalGoalsScreen({super.key});

  @override
  ConsumerState<PersonalGoalsScreen> createState() => _GoalsState();
}

class _GoalsState extends ConsumerState<PersonalGoalsScreen> {
  String? _pending;
  String? _failed;
  String? _message;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _refresh() {
    setState(() => _failed = null);
    ref.invalidate(personalGoalsProvider);
  }

  void _edit([GoalDocument? goal]) {
    final actions = ref.read(goalActionsProvider);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => GoalEditorDialog(goal: goal, actions: actions),
    );
  }

  Future<void> _toggle(GoalDocument goal, String id, bool completed) async {
    if (_pending != null) return;
    final actions = ref.read(goalActionsProvider);
    setState(() {
      _failed = null;
      _pending = goal.metadata.id;
    });
    try {
      await actions.save(goal.setCompleted(id, completed), create: false);
    } catch (error) {
      if (mounted) {
        setState(() {
          _failed = goal.metadata.id;
          _message = repositoryWriteMessage(
            error,
            context.tr("Could not update this milestone. Try again."),
          );
        });
      }
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(personalGoalsProvider);
    final today = ref.watch(personalTodayProvider);
    final enabled = _pending == null && state.asData != null;
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: () => context.go('/personal'),
                icon: const Icon(Icons.arrow_back),
                label: Text(context.tr("Personal dashboard")),
              ),
              Semantics(
                header: true,
                child: Text(
                  context.tr("Personal goals"),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: enabled ? () => _edit() : null,
                    icon: const Icon(Icons.add),
                    label: Text(context.tr("Add goal")),
                  ),
                  OutlinedButton.icon(
                    onPressed: _pending == null ? _refresh : null,
                    icon: const Icon(Icons.refresh),
                    label: Text(context.tr("Refresh goals")),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        RepositoryStateView(
          sliver: true,
          state: state,
          loadingLabel: context.tr("Loading goals"),
          errorMessage: context.tr("Goals could not be loaded. Please retry."),
          retryLabel: context.tr("Retry goals"),
          onRetry: _refresh,
          builder: (goals) => goals.isEmpty
              ? sectionBox(
                  AppEmptyState(
                    message: context.tr(
                      "No goals yet. Add a goal to get started.",
                    ),
                  ),
                )
              : LazySectionRows(
                  count: goals.length,
                  builder: (_, index) => _card(goals[index], today, enabled),
                ),
        ),
        sectionBox(const SizedBox(height: 24)),
      ],
    );
  }

  Widget _card(GoalDocument goal, String? today, bool enabled) {
    final id = goal.metadata.id;
    final theme = Theme.of(context);
    return Card(
      key: ValueKey('goal-$id'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(goal.title, style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: 4),
            Text(
              context.feedback(goal.targetLabel(today)),
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Text(goal.description),
            const SizedBox(height: 16),
            GoalProgressView(goal.progress),
            for (final item in goal.milestones.items)
              CheckboxListTile(
                key: ValueKey('milestone-$id-${item.id}'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(item.title),
                value: item.isCompleted,
                onChanged: enabled
                    ? (value) => _toggle(goal, item.id, value!)
                    : null,
              ),
            if (_pending == id)
              Semantics(
                liveRegion: true,
                child: Text(context.tr("Saving milestone…")),
              ),
            if (_failed == id)
              AppErrorBanner(
                message: _message!,
                actionLabel: context.tr("Reload goals"),
                onAction: _refresh,
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: enabled ? () => _edit(goal) : null,
                icon: const Icon(Icons.edit_outlined),
                label: Text(context.tr("Edit goal")),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
