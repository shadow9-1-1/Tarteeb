import '../../../core/theme/app_theme.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/workspace_actions.dart';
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
import '../application/campus_providers.dart';
import '../domain/campus_data.dart';
import 'course_management.dart';
import 'course_detail_screen.dart';
import 'course_resources_screen.dart';

/// Every section scrolls with the workspace, including at large text sizes.
class CampusScreen extends ConsumerWidget {
  const CampusScreen({this.section, this.courseId, super.key});
  final String? section, courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => section == 'resources'
      ? const CourseResourcesScreen()
      : ref.watch(liveDashboardEnabledProvider)
      ? section == 'course' && courseId != null
            ? CourseDetailScreen(key: ValueKey(courseId), courseId: courseId!)
            : ModeDashboardScreen(
                mode: TaskMode.campus,
                section: section,
                courseId: courseId,
                courseManagement: section == 'courses' || section == 'course'
                    ? CourseManagement(courseId: courseId)
                    : null,
              )
      : SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.page),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (section != null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: () => context.go('/campus'),
                          icon: const Icon(Icons.arrow_back),
                          label: Text(context.tr("Home")),
                        ),
                      ),
                    ref
                        .watch(campusDataProvider)
                        .when(
                          skipLoadingOnRefresh: false,
                          loading: () => Column(
                            children: [
                              CampusIllustration(icon: Icons.school_outlined),
                              AppLoader(
                                label: context.tr("Loading your schedule"),
                              ),
                            ],
                          ),
                          error: (error, _) => RepositoryError(
                            error: error,
                            fallback: context.tr(
                              "Courses could not be loaded. Please try again.",
                            ),
                            retryLabel: context.tr("Retry"),
                            onRetry: () => ref.invalidate(campusDataProvider),
                          ),
                          data: (data) => _content(context, data),
                        ),
                  ],
                ),
              ),
            ),
          ),
        );

  Widget _content(BuildContext context, CampusData data) {
    if (section == 'course') {
      final matches = data.courses.where((course) => course.id == courseId);
      if (matches.isEmpty) {
        return AppEmptyState(
          title: context.tr("Course not found"),
          message: context.tr(
            "Return to the dashboard to choose a sample course.",
          ),
        );
      }
      final course = matches.first;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(context, course.title),
          Text('${course.code} · ${course.instructor}\n${course.room}'),
          const SizedBox(height: AppSpacing.lg),
          _events(
            context,
            context.tr("Classes"),
            data.classes.where((e) => e.courseId == course.id).toList(),
          ),
          _events(
            context,
            context.tr("Deadlines"),
            data.deadlines.where((e) => e.courseId == course.id).toList(),
          ),
          AppEmptyState(
            icon: Icons.folder_open_outlined,
            title: context.tr("Course materials"),
            message: context.tr("Sign in to add course links and notes."),
          ),
        ],
      );
    }
    if (section == 'deadlines') {
      return _events(context, context.tr("Upcoming deadlines"), data.deadlines);
    }
    if (section == 'courses') return _courses(context, data.courses);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            context.tr("Your schedule"),
            style: theme.textTheme.headlineMedium,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          context.tr("Wednesday, 11 November · Sample week"),
          style: theme.textTheme.bodyMedium!.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Card(
          color: AppTheme.charcoal,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr("Make room for a focused day."),
                  style: theme.textTheme.titleLarge!.copyWith(
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.tr(
                    "{0} classes · {1} upcoming deadlines · {2} courses",
                    [
                      data.classes.length,
                      data.deadlines.length,
                      data.courses.length,
                    ],
                  ),
                  style: theme.textTheme.bodyMedium!.copyWith(
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        WorkspaceActions(
          children: [
            FilledButton.icon(
              onPressed: () => context.go('/campus/tasks'),
              icon: const Icon(Icons.checklist),
              label: Text(context.tr("Tasks")),
            ),
            for (final action in [
              (
                context.tr("Class schedule"),
                'classes',
                Icons.calendar_today_outlined,
              ),
              (
                context.tr("Upcoming exams"),
                'exams',
                Icons.event_note_outlined,
              ),
              (context.tr("Courses"), "courses", Icons.menu_book_outlined),
              (context.tr("Deadlines"), 'deadlines', Icons.flag_outlined),

              (
                context.tr("Resources"),
                'resources',
                Icons.folder_open_outlined,
              ),
            ])
              OutlinedButton.icon(
                onPressed: () => context.go('/campus/${action.$2}'),
                icon: Icon(action.$3),
                label: Text(action.$1),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide =
                constraints.maxWidth >= 760 &&
                MediaQuery.textScalerOf(context).scale(16) <= 24;
            final classes = _events(
              context,
              context.tr("Upcoming classes"),
              data.classes.take(2).toList(),
              link: 'classes',
            );
            final deadlines = _events(
              context,
              context.tr("Due next"),
              data.deadlines.take(2).toList(),
              link: 'deadlines',
            );
            return wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: classes),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(child: deadlines),
                    ],
                  )
                : Column(children: [classes, deadlines]);
          },
        ),
        _courses(context, data.courses),
        const SizedBox(height: AppSpacing.md),
        Text(
          context.tr(
            "Sample data only. No calendar is connected and no reminders are scheduled.",
          ),
        ),
      ],
    );
  }

  Widget _heading(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
    ),
  );

  Widget _events(
    BuildContext context,
    String title,
    List<CampusEvent> events, {
    String? link,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading(context, title),
      if (events.isEmpty)
        AppEmptyState(
          icon: Icons.event_available_outlined,
          title: context.tr("A little breathing room"),
          message: context.tr("Nothing is scheduled here yet."),
        ),
      for (final event in events)
        CampusTile(
          title: event.title,
          eyebrow: event.when,
          detail: event.detail,
          icon: Icons.event_note_outlined,
          onTap: section == 'course'
              ? null
              : () => context.go('/campus/courses/${event.courseId}'),
        ),
      if (link != null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () => context.go('/campus/$link'),
            child: Text(context.tr("View all {0}", [link])),
          ),
        ),
      const SizedBox(height: AppSpacing.lg),
    ],
  );

  Widget _courses(BuildContext context, List<CampusCourse> courses) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading(context, context.tr("Your courses")),
      if (courses.isEmpty)
        AppEmptyState(
          icon: Icons.school_outlined,
          title: context.tr("A fresh semester"),
          message: context.tr(
            "Your courses will appear here when they are available.",
          ),
        ),
      LayoutBuilder(
        builder: (context, constraints) => Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            for (final course in courses)
              SizedBox(
                width:
                    constraints.maxWidth >= 900 &&
                        MediaQuery.textScalerOf(context).scale(16) <= 24
                    ? (constraints.maxWidth - 2 * AppSpacing.md) / 3
                    : constraints.maxWidth,
                child: CampusTile(
                  title: course.title,
                  eyebrow: course.code,
                  detail: '${course.instructor}\n${course.room}',
                  icon: Icons.menu_book_outlined,
                  onTap: () => context.go('/campus/courses/${course.id}'),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class CampusTile extends StatelessWidget {
  const CampusTile({
    required this.title,
    required this.eyebrow,
    required this.detail,
    required this.icon,
    required this.onTap,
    super.key,
  });
  final String title, eyebrow, detail;
  final IconData icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: colors.primary, size: 19),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      eyebrow,
                      style: theme.textTheme.titleSmall!.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ),
                  if (onTap != null)
                    Icon(
                      Icons.chevron_right,
                      color: colors.onSurfaceVariant,
                      semanticLabel: context.tr("Open course"),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                detail,
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CampusIllustration extends StatelessWidget {
  const CampusIllustration({required this.icon, super.key});
  final IconData icon;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: CircleAvatar(
        radius: 56,
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        child: Icon(
          icon,
          size: 56,
          color: Theme.of(context).colorScheme.onSecondaryContainer,
        ),
      ),
    ),
  );
}
