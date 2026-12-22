import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../application/gpa_provider.dart';
import '../domain/gpa.dart';
import 'gpa_editor.dart';

String _creditLabel(BuildContext context, double? amount) {
  if (amount == null) return context.tr("— credits");
  final number = double.parse(amount.toStringAsPrecision(12));
  return '${gpaNumber(number)} ${context.tr(number == 1 ? 'credit' : 'credits')}';
}

class GpaScreen extends ConsumerStatefulWidget {
  const GpaScreen({super.key});
  @override
  ConsumerState<GpaScreen> createState() => _GpaScreenState();
}

class _GpaScreenState extends ConsumerState<GpaScreen> {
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

  void _refresh() => ref.invalidate(gpaProvider);

  void _edit(GpaEstimate estimate, [CourseDocument? course]) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => GpaEditor(estimate: estimate, course: course),
    );
  }

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(liveDashboardEnabledProvider);
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Wrap(
            spacing: 12,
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
              if (live)
                IconButton(
                  tooltip: context.tr("Refresh GPA"),
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                ),
            ],
          ),
        ),
        if (!live)
          sectionBox(
            AppEmptyState(
              title: context.tr("GPA estimator"),
              message: context.tr("Sign in to use your Campus courses."),
            ),
          )
        else
          RepositoryStateView(
            sliver: true,
            state: ref.watch(gpaProvider),
            loadingLabel: context.tr("Loading GPA estimate"),
            errorMessage: context.tr("Could not load your grades and credits."),
            onRetry: _refresh,
            builder: (data) => SliverMainAxisGroup(
              slivers: [
                sectionBox(_Summary(data: data, configure: () => _edit(data))),
                if (data.courses.isEmpty)
                  sectionBox(
                    AppEmptyState(
                      title: context.tr("No active courses"),
                      message: context.tr(
                        "Add a course in Courses to enter a grade and credits.",
                      ),
                    ),
                  )
                else
                  LazySectionRows(
                    count: data.courses.length,
                    builder: (context, i) {
                      final course = data.courses[i];
                      final grade = course.grade;
                      final points = data.scale[grade];
                      final credits = course.credits;
                      final reason = grade == null
                          ? context.tr("No grade yet")
                          : points == null
                          ? context.tr("Grade {0} is outside your scale", [
                              grade,
                            ])
                          : credits == null
                          ? context.tr("Credits missing")
                          : credits == 0
                          ? context.tr("Zero credits")
                          : null;
                      return Card(
                        key: ValueKey('gpa-${course.metadata.id}'),
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 6,
                            children: [
                              Text(
                                '${course.code} · ${course.title}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(course.term),
                              Text(
                                context.tr("Grade {0} · {1}", [
                                  grade ?? '—',
                                  _creditLabel(context, credits),
                                ]),
                              ),
                              if (reason != null)
                                Text(context.tr("{0} · Excluded", [reason]))
                              else
                                Text(
                                  context.tr("{0} points per credit", [
                                    gpaNumber(points!),
                                  ]),
                                ),
                              TextButton.icon(
                                key: ValueKey(
                                  'edit-grade-${course.metadata.id}',
                                ),
                                onPressed: () => _edit(data, course),
                                icon: const Icon(Icons.edit_outlined),
                                label: Text(
                                  grade == null
                                      ? context.tr("Enter grade and credits")
                                      : context.tr("Edit grade and credits"),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.data, required this.configure});
  final GpaEstimate data;
  final VoidCallback configure;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = data.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          color: theme.colorScheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    context.tr("GPA estimate"),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (result == null)
                  Text(
                    context.tr(
                      "Enter a grade and positive credits for at least one course to see an estimate.",
                    ),
                  )
                else
                  Text(
                    '${result.toStringAsFixed(2)} / ${gpaNumber(data.maximum)}',
                    style: theme.textTheme.headlineLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                Text(
                  context.tr("{0} of {1} {2} included · {3}", [
                    data.included,
                    data.courses.length,
                    context.tr(data.courses.length == 1 ? 'course' : 'courses'),
                    _creditLabel(context, data.credits),
                  ]),
                ),
                Text(
                  context.tr(
                    "For planning only. Your official GPA may differ.",
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: configure,
                  icon: const Icon(Icons.tune),
                  label: Text(context.tr("Configure grading scale")),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(context.tr("Course grades"), style: theme.textTheme.titleLarge),
        Text(
          context.tr(
            "Each grade is weighted by course credits. Changes to credits also update the course.",
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
