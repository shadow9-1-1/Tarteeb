import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/state/app_clock.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/lazy_sections.dart';
import '../../../../core/widgets/repository_state_view.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/presentation/task_navigation.dart';
import '../application/summary_view_model.dart';
import '../domain/productivity_summary.dart';
import 'summary_range_form.dart';

class SummaryScreen extends ConsumerStatefulWidget {
  const SummaryScreen({
    required this.mode,
    this.range,
    this.habitSection,
    this.refreshHabits,
    super.key,
  });
  final TaskMode mode;
  final SummaryRange? range;
  final Widget Function(ProductivitySummary)? habitSection;
  final void Function(WidgetRef)? refreshHabits;
  @override
  ConsumerState<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends ConsumerState<SummaryScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    ref.invalidate(summaryRecordsProvider(widget.mode));
    widget.refreshHabits?.call(ref);
  }

  void _apply(SummaryRange range) => context.go(range.location(widget.mode));
  @override
  Widget build(BuildContext context) {
    ref.watch(accountSettingsStateProvider);
    final zone =
        ref.watch(accountSettingsViewModelProvider)?.state.settings.timeZone ??
        'UTC';
    SummaryRange recent() =>
        SummaryRange.lastSevenDays(ref.read(appClockProvider)(), zone);
    if (widget.range == null) ref.watch(appNowProvider);
    final range = widget.range ?? recent();
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr("{0} summary", [
                  context.tr(
                    widget.mode == TaskMode.campus ? 'Campus' : 'Personal',
                  ),
                ]),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text(
                widget.habitSection == null
                    ? context.tr(
                        "Completed tasks and recorded focus time for your selected dates.",
                      )
                    : context.tr(
                        "Review completed tasks, recorded focus time and habit performance.",
                      ),
              ),
              const SizedBox(height: 16),
              SummaryRangeForm(
                key: ValueKey(range),
                range: range,
                onApply: _apply,
              ),
              Wrap(
                spacing: 12,
                children: [
                  TextButton(
                    onPressed: () => _apply(recent()),
                    child: Text(context.tr("Last 7 days")),
                  ),
                  TextButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: Text(context.tr("Refresh summary")),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (range.error == null)
          RepositoryStateView(
            sliver: true,
            state: ref.watch(summaryViewModelProvider((widget.mode, range))),
            loadingLabel: context.tr("Loading your summary"),
            errorMessage: context.tr(
              "Your summary could not be loaded. Please retry.",
            ),
            onRetry: _refresh,
            builder: (summary) => _SummaryResults(
              summary: summary,
              habitSection: widget.habitSection?.call(summary),
            ),
          ),
        sectionBox(const SizedBox(height: 24)),
      ],
    );
  }
}

class _SummaryResults extends StatelessWidget {
  const _SummaryResults({required this.summary, this.habitSection});
  final ProductivitySummary summary;
  final Widget? habitSection;
  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      sectionBox(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr("{0} through {1} · {2}", [
                context.displayDate(summary.range.from),
                context.displayDate(summary.range.until),
                summary.timeZone,
              ]),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SummaryMetric(
                  label: context.tr("Completed tasks"),
                  value: '${summary.completedTasks.length}',
                ),
                SummaryMetric(
                  label: context.tr("Recorded focus time"),
                  value: context.feedback(summary.focusTimeLabel),
                ),
                SummaryMetric(
                  label: context.tr("Recorded sessions"),
                  value: '${summary.focusSessions.length}',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              habitSection == null
                  ? context.tr(
                      "Dates include both endpoints. Tasks use their latest completion date. Focus sessions count on the date they ended, using recorded focus time rather than elapsed time.",
                    )
                  : context.tr(
                      "Both dates are included. Tasks count on completion. Repeating tasks count once per checked date. Focus time belongs to the day each session ended.",
                    ),
            ),
            if (summary.undatedCompletedTasks > 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  context.tr(
                    "{0} completed tasks have no recorded completion date and are excluded from the date totals.",
                    [summary.undatedCompletedTasks],
                  ),
                ),
              ),
            if (summary.isEmpty && habitSection == null)
              AppEmptyState(
                title: context.tr("No activity in this range"),
                message: context.tr(
                  "Complete a task or save a focus session, or choose different dates.",
                ),
              ),
          ],
        ),
      ),
      ?habitSection,
      if (summary.completedTasks.isNotEmpty)
        sectionBox(
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Text(
              context.tr("Completed tasks in this range"),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ),
      LazySectionRows(
        count: summary.completedTasks.length,
        builder: (context, index) {
          final task = summary.completedTasks[index];
          return Card(
            child: ListTile(
              title: Text(task.title),
              subtitle: Text(
                task.repeat != null
                    ? context.tr("Completed occurrence · {0}", [
                        context.displayDate(task.dueDate),
                      ])
                    : context.tr("Completed {0}", [
                        context.displayDate(
                          summary.localDate(task.completedAt!),
                        ),
                      ]),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  context.push(TaskNavigation.detail(summary.mode, task.id)),
            ),
          );
        },
      ),
      if (summary.focusSessions.isNotEmpty)
        sectionBox(
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Text(
              context.tr("Focus sessions in this range"),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ),
      LazySectionRows(
        count: summary.focusSessions.length,
        builder: (context, index) {
          final session = summary.focusSessions[index];
          return Card(
            child: ListTile(
              title: Text(
                context.feedback(
                  ProductivitySummary.formatDuration(session.durationSeconds),
                ),
              ),
              subtitle: Text(
                context.tr("Recorded {0}", [
                  context.displayDate(summary.localDate(session.endedAt)),
                ]),
              ),
            ),
          );
        },
      ),
    ],
  );
}

class SummaryMetric extends StatelessWidget {
  const SummaryMetric({required this.label, required this.value, super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Semantics(
    label: context.tr('{0}: {1}', [label, value]),
    excludeSemantics: true,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(value, style: Theme.of(context).textTheme.headlineSmall),
            Text(label),
          ],
        ),
      ),
    ),
  );
}
