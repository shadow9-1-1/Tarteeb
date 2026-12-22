import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_confirmation_sheet.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_error.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../application/routine_providers.dart';
import '../application/personal_today_provider.dart';
import '../domain/personal_routine.dart';
import 'routine_editor_dialog.dart';

class RoutinesButton extends StatelessWidget {
  const RoutinesButton({super.key});

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => context.go('/personal/routines'),
    icon: const Icon(Icons.format_list_numbered),
    label: Text(context.tr("Routines")),
  );
}

class RoutinePreview extends ConsumerWidget {
  const RoutinePreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routines = ref.watch(personalRoutinesProvider).asData?.value;
    if (routines == null || routines.isEmpty) return const SizedBox.shrink();
    final today = ref.watch(personalTodayProvider);
    if (today == null) return const SizedBox.shrink();
    final open = routines.where(
      (r) => r.stepsOn(today).completed < r.steps.items.length,
    );
    final next = open.firstOrNull;
    final remaining = open.length;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () => context.go('/personal/routines'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr("Today’s routines"),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                context.tr("{0} of {1} {2} complete", [
                  routines.length - remaining,
                  routines.length,
                  context.tr(routines.length == 1 ? 'routine' : 'routines'),
                ]),
              ),
              if (next != null) ...[
                const SizedBox(height: 8),
                Text(
                  '${context.tr(next.type.label)} · ${next.title}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  context.tr("Next step · {0}", [
                    next
                        .stepsOn(today)
                        .items
                        .firstWhere((s) => !s.isCompleted)
                        .title,
                  ]),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class PersonalRoutinesScreen extends ConsumerStatefulWidget {
  const PersonalRoutinesScreen({super.key});

  @override
  ConsumerState<PersonalRoutinesScreen> createState() => _RoutinesState();
}

class _RoutinesState extends ConsumerState<PersonalRoutinesScreen> {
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
    ref.invalidate(personalRoutinesProvider);
  }

  void _edit([RoutineDocument? routine]) {
    final actions = ref.read(routineActionsProvider);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RoutineEditorDialog(routine: routine, actions: actions),
    );
  }

  Future<void> _change(
    RoutineDocument routine, {
    String? step,
    bool? completed,
  }) async {
    if (_pending != null) return;
    final actions = ref.read(routineActionsProvider);
    if (step == null) {
      final restart = await showAppConfirmationSheet(
        context: context,
        title: context.tr("Start again?"),
        message: context.tr(
          "Clear today’s checks for this routine and keep all its steps.",
        ),
        confirmLabel: context.tr("Start again"),
        cancelLabel: context.tr("Cancel"),
      );
      if (!mounted ||
          !restart ||
          !identical(actions, ref.read(routineActionsProvider))) {
        return;
      }
    }
    final today = currentPersonalDay(ref);
    if (today == null) return;
    ref.invalidate(personalTodayProvider);
    setState(() {
      _failed = null;
      _pending = routine.metadata.id;
    });
    try {
      final updated = step == null
          ? routine.restart(today)
          : routine.setStep(today, step, completed!);
      await actions.save(updated, create: false);
    } catch (error) {
      if (mounted) {
        setState(() {
          _failed = routine.metadata.id;
          _message = repositoryWriteMessage(
            error,
            context.tr("Could not update this routine. Try again."),
          );
        });
      }
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(personalRoutinesProvider);
    final today = ref.watch(personalTodayProvider);
    final enabled = _pending == null && state.asData != null && today != null;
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
                  context.tr("Personal routines"),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              Text(
                today == null
                    ? context.tr("Waiting for your profile time zone…")
                    : context.tr(
                        "Today · {0}\nSteps reset each day. Your routines stay saved.",
                        [context.displayDate(today)],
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
                    label: Text(context.tr("Add routine")),
                  ),
                  OutlinedButton.icon(
                    onPressed: _pending == null ? _refresh : null,
                    icon: const Icon(Icons.refresh),
                    label: Text(context.tr("Refresh routines")),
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
          loadingLabel: context.tr("Loading routines"),
          errorMessage: context.tr(
            "Routines could not be loaded. Please retry.",
          ),
          retryLabel: context.tr("Retry routines"),
          onRetry: _refresh,
          builder: (routines) => routines.isEmpty
              ? sectionBox(
                  AppEmptyState(
                    message: context.tr(
                      "No routines yet. Add a routine to get started.",
                    ),
                  ),
                )
              : LazySectionRows(
                  count: routines.length,
                  builder: (_, index) => _card(routines[index], today, enabled),
                ),
        ),
        sectionBox(const SizedBox(height: 24)),
      ],
    );
  }

  Widget _card(RoutineDocument routine, String? today, bool enabled) {
    final id = routine.metadata.id;
    final steps = today == null ? null : routine.stepsOn(today);
    final theme = Theme.of(context);
    return Card(
      key: ValueKey('routine-$id'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(switch (routine.type) {
                  RoutineType.morning => Icons.wb_sunny_outlined,
                  RoutineType.evening => Icons.nights_stay_outlined,
                  RoutineType.custom => Icons.tune_outlined,
                }),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr(routine.type.label),
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Semantics(
              header: true,
              child: Text(routine.title, style: theme.textTheme.titleLarge),
            ),
            if (steps != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: steps.completed / steps.items.length,
              ),
              const SizedBox(height: 6),
              Text(
                context.tr("{0} of {1} {2} complete", [
                  steps.completed,
                  steps.items.length,
                  context.tr(steps.items.length == 1 ? 'step' : 'steps'),
                ]),
              ),
              for (final item in steps.items)
                CheckboxListTile(
                  key: ValueKey('step-$id-${item.id}'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(item.title),
                  value: item.isCompleted,
                  onChanged: enabled
                      ? (value) =>
                            _change(routine, step: item.id, completed: value!)
                      : null,
                ),
            ],
            if (_pending == id)
              Semantics(
                liveRegion: true,
                child: Text(context.tr("Saving changes…")),
              ),
            if (_failed == id)
              AppErrorBanner(
                message: _message!,
                actionLabel: context.tr("Reload routines"),
                onAction: _refresh,
              ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: enabled ? () => _edit(routine) : null,
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(context.tr("Edit routine")),
                ),
                if (steps != null && steps.completed > 0)
                  TextButton.icon(
                    onPressed: enabled ? () => _change(routine) : null,
                    icon: const Icon(Icons.restart_alt),
                    label: Text(context.tr("Start again")),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
