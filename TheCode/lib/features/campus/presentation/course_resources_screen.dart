import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/course_resource_providers.dart';
import '../application/course_file_view_model.dart';
import 'course_files_section.dart';
import 'course_resource_dialog.dart';

class CourseResourcesScreen extends ConsumerStatefulWidget {
  const CourseResourcesScreen({this.courseId, super.key});
  final String? courseId;
  @override
  ConsumerState<CourseResourcesScreen> createState() =>
      _CourseResourcesScreenState();
}

class _CourseResourcesScreenState extends ConsumerState<CourseResourcesScreen> {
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
    final id = widget.courseId;
    if (id == null) {
      ref.invalidate(courses.list(TaskMode.campus));
    } else {
      ref.invalidate(courseMaterialsProvider(id));
      ref.invalidate(courseFilesProvider(id));
    }
  }

  void _edit(
    CourseDocument course, {
    CourseResourceDocument? item,
    bool archive = false,
  }) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          CourseResourceDialog(course: course, item: item, archive: archive),
    );
  }

  Future<void> _open(String link) async {
    try {
      if (await ref.read(openResourceLinkProvider)(Uri.parse(link))) return;
    } catch (_) {
      // Platform errors can contain the private URL. Offer manual copying.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr("Could not open this link. Select the URL to copy it."),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.courseId;
    final live = ref.watch(liveDashboardEnabledProvider);
    // Keep an in-progress picker alive while resume refreshes the parent.
    final files = live && id != null
        ? ref.watch(courseFileRepositoryProvider)
        : null;
    if (files != null && id != null) ref.watch(courseFileViewModelProvider(id));
    final materials = live && id != null
        ? ref.watch(courseMaterialsProvider(id))
        : null;
    final enabled =
        files != null &&
        files.ownerId == materials?.asData?.value?.course.metadata.ownerId;
    final noFiles =
        !enabled ||
        ref.watch(courseFilesProvider(id!)).asData?.value.isEmpty == true;
    final theme = Theme.of(context);
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Wrap(
            spacing: 12,
            children: [
              TextButton.icon(
                onPressed: () =>
                    context.go(id == null ? '/campus' : '/campus/resources'),
                icon: const Icon(Icons.arrow_back),
                label: Text(
                  id == null
                      ? context.tr("Campus dashboard")
                      : context.tr("All resources"),
                ),
              ),
              TextButton(
                onPressed: () => context.go(
                  id == null ? '/campus/courses' : '/campus/courses/$id',
                ),
                child: Text(
                  id == null
                      ? context.tr("Courses")
                      : context.tr("Course details"),
                ),
              ),
              if (live)
                IconButton(
                  tooltip: context.tr("Refresh resources"),
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                ),
            ],
          ),
        ),
        if (!live)
          sectionBox(
            AppEmptyState(
              title: context.tr("Your resource shelf"),
              message: context.tr("Sign in to add course links and notes."),
            ),
          )
        else if (id == null)
          RepositoryStateView(
            sliver: true,
            state: ref.watch(courses.list(TaskMode.campus)),
            loadingLabel: context.tr("Loading courses"),
            errorMessage: context.tr("Could not load courses."),
            onRetry: _refresh,
            builder: (records) {
              final sorted = records.toList()
                ..sort((a, b) {
                  final term = a.term.compareTo(b.term);
                  if (term != 0) return term;
                  final code = a.code.compareTo(b.code);
                  return code != 0
                      ? code
                      : a.metadata.id.compareTo(b.metadata.id);
                });
              return SliverMainAxisGroup(
                slivers: [
                  sectionBox(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr("Your resource shelf"),
                          style: theme.textTheme.headlineSmall,
                        ),
                        Text(
                          context.tr(
                            "Choose a course to view its files, links and notes.",
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                  if (sorted.isEmpty)
                    sectionBox(
                      AppEmptyState(
                        title: context.tr("No active courses"),
                        message: context.tr(
                          "Add a course in Courses to start saving resources.",
                        ),
                      ),
                    ),
                  LazySectionRows(
                    count: sorted.length,
                    builder: (context, i) {
                      final course = sorted[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          key: ValueKey('resources-${course.metadata.id}'),
                          title: Text('${course.code} · ${course.title}'),
                          subtitle: Text(course.term),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.go(
                            '/campus/resources/${Uri.encodeComponent(course.metadata.id)}',
                          ),
                        ),
                      );
                    },
                  ),
                ],
              );
            },
          )
        else
          RepositoryStateView<CourseMaterials?>(
            sliver: true,
            state: materials!,
            loadingLabel: context.tr("Loading links and notes"),
            errorMessage: context.tr("Could not load resources."),
            onRetry: _refresh,
            builder: (data) {
              if (data == null) {
                return sectionBox(
                  AppEmptyState(
                    title: context.tr("Course unavailable"),
                    message: context.tr(
                      "Choose an active course from All resources.",
                    ),
                  ),
                );
              }
              final course = data.course;
              return SliverMainAxisGroup(
                slivers: [
                  sectionBox(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Text(
                          context.tr(
                            enabled ? "Course resources" : "Links and notes",
                          ),
                          style: theme.textTheme.headlineSmall,
                        ),
                        Text(
                          '${course.code} · ${course.title} · ${course.term}',
                          style: theme.textTheme.titleMedium,
                        ),
                        FilledButton.icon(
                          onPressed: () => _edit(course),
                          icon: const Icon(Icons.add),
                          label: Text(context.tr("Add resource")),
                        ),
                        const SizedBox(height: 4),
                      ],
                    ),
                  ),
                  if (enabled) CourseFilesSection(courseId: id),
                  if (data.items.isEmpty && noFiles)
                    sectionBox(
                      AppEmptyState(
                        title: context.tr("No resources yet"),
                        message: context.tr(
                          "Save a reading link or a note for this course.",
                        ),
                      ),
                    ),
                  LazySectionRows(
                    count: data.items.length,
                    builder: (context, i) {
                      final item = data.items[i];
                      final url = item.url;
                      return Card(
                        key: ValueKey('resource-${item.metadata.id}'),
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 10,
                            children: [
                              if (url != null)
                                SelectableText(
                                  url,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              if (item.notes.isNotEmpty)
                                SelectableText(item.notes),
                              Wrap(
                                spacing: 8,
                                children: [
                                  if (url != null)
                                    TextButton.icon(
                                      onPressed: () => _open(url),
                                      icon: const Icon(Icons.open_in_new),
                                      label: Text(context.tr("Open link")),
                                    ),
                                  TextButton.icon(
                                    onPressed: () => _edit(course, item: item),
                                    icon: const Icon(Icons.edit_outlined),
                                    label: Text(context.tr("Edit")),
                                  ),
                                  IconButton(
                                    tooltip: context.tr("Archive resource"),
                                    onPressed: () => _edit(
                                      course,
                                      item: item,
                                      archive: true,
                                    ),
                                    icon: const Icon(Icons.archive_outlined),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              );
            },
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}
