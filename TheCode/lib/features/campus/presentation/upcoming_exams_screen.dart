import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../application/campus_providers.dart';
import '../application/upcoming_exam_providers.dart';
import '../domain/meeting_form.dart';
import '../domain/upcoming_exams.dart';

class UpcomingExamsScreen extends ConsumerStatefulWidget {
  const UpcomingExamsScreen({super.key});

  @override
  ConsumerState<UpcomingExamsScreen> createState() =>
      _UpcomingExamsScreenState();
}

class _UpcomingExamsScreenState extends ConsumerState<UpcomingExamsScreen> {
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
    if (ref.read(liveDashboardEnabledProvider)) {
      ref.invalidate(examRecordsProvider);
    } else {
      ref.invalidate(campusDataProvider);
    }
  }

  Future<void> _openCourse(String id) async {
    await context.push(
      '/campus/courses/${Uri.encodeComponent(id)}',
      extra: 'exams',
    );
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final sample = !ref.watch(liveDashboardEnabledProvider);
    final theme = Theme.of(context);
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: () => context.go('/campus'),
                    icon: const Icon(Icons.arrow_back),
                    label: Text(context.tr("Campus dashboard")),
                  ),
                  TextButton(
                    onPressed: () => context.go('/campus/courses'),
                    child: Text(context.tr("Courses")),
                  ),
                  IconButton(
                    tooltip: context.tr("Refresh exams"),
                    icon: const Icon(Icons.refresh),
                    onPressed: _refresh,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Semantics(
                header: true,
                child: Text(
                  context.tr("Upcoming exams"),
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        RepositoryStateView<UpcomingExams>(
          sliver: true,
          state: ref.watch(upcomingExamsProvider),
          loadingLabel: context.tr("Loading exams"),
          errorMessage: context.tr("Exams could not be loaded. Please retry."),
          onRetry: _refresh,
          isEmpty: (list) => list.entries.isEmpty,
          empty: AppEmptyState(
            icon: Icons.event_available_outlined,
            title: context.tr("No upcoming exams"),
            message: sample
                ? context.tr("No exams in this sample.")
                : context.tr(
                    "Open a course and choose Add exam to schedule one.",
                  ),
          ),
          builder: (list) => SliverMainAxisGroup(
            slivers: [
              sectionBox(
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    sample
                        ? context.tr("Sample as of Nov 11, 2026 at 09:00 UTC")
                        : context.tr("Times shown in {0}", [list.timeZone]),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              LazySectionRows(
                count: list.entries.length,
                builder: (context, index) {
                  final entry = list.entries[index];
                  return _ExamCard(
                    key: ValueKey('exam-${entry.exam.metadata.id}'),
                    entry: entry,
                    onTap: () => _openCourse(entry.course.metadata.id),
                  );
                },
              ),
            ],
          ),
        ),
        sectionBox(const SizedBox(height: 24)),
      ],
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({required this.entry, required this.onTap, super.key});
  final ExamCountdown entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final course = entry.course, exam = entry.exam;
    final start = entry.localStart;
    final date = MaterialLocalizations.of(context).formatFullDate(start);
    final time = meetingTime(start.hour * 60 + start.minute);
    final accent = entry.inProgress ? colors.tertiary : colors.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      entry.inProgress ? Icons.timelapse : Icons.schedule,
                      color: accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr(
                          entry.inProgress
                              ? 'In progress · {0} left'
                              : 'Starts in {0}',
                          [
                            context.arabic
                                ? entry.countdown
                                      .replaceAll('days', 'أيام')
                                      .replaceAll('day', 'يوم')
                                      .replaceAll('hr', 'س')
                                      .replaceAll('min', 'د')
                                      .replaceAll('sec', 'ث')
                                : entry.countdown,
                          ],
                        ),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: accent,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      semanticLabel: context.tr("Open course"),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '${course.code} · ${course.title}',
                  style: theme.textTheme.titleLarge,
                ),
                Text(
                  course.term,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Text('$date · $time', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  context.tr("{0} min · {1}", [
                    exam.durationMinutes,
                    exam.location,
                  ]),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
