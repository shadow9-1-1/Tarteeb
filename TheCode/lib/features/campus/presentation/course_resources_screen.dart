import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/course_resource_providers.dart';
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
        const SnackBar(
          content: Text('Could not open this link. Select the URL to copy it.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.courseId;
    final live = ref.watch(liveDashboardEnabledProvider);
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
                label: Text(id == null ? 'Campus dashboard' : 'All resources'),
              ),
              TextButton(
                onPressed: () => context.go(
                  id == null ? '/campus/courses' : '/campus/courses/$id',
                ),
                child: Text(id == null ? 'Courses' : 'Course details'),
              ),
              if (live)
                IconButton(
                  tooltip: 'Refresh resources',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                ),
            ],
          ),
        ),
        if (!live)
          sectionBox(
            const AppEmptyState(
              title: 'Your resource shelf',
              message: 'Sign in to add course links and notes.',
            ),
          )
        else if (id == null)
          RepositoryStateView(
            sliver: true,
            state: ref.watch(courses.list(TaskMode.campus)),
            loadingLabel: 'Loading courses',
            errorMessage: 'Could not load courses.',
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
                          'Your resource shelf',
                          style: theme.textTheme.headlineSmall,
                        ),
                        const Text(
                          'Choose a course to view its links and notes.',
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                  if (sorted.isEmpty)
                    sectionBox(
                      const AppEmptyState(
                        title: 'No active courses',
                        message: 'Add a course in Courses to start saving resources.',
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
                            '/campus/resources/${course.metadata.id}',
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
            state: ref.watch(courseMaterialsProvider(id)),
            loadingLabel: 'Loading links and notes',
            errorMessage: 'Could not load resources.',
            onRetry: _refresh,
            builder: (data) {
              if (data == null) {
                return sectionBox(
                  const AppEmptyState(
                    title: 'Course unavailable',
                    message: 'Choose an active course from All resources.',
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
                          'Links and notes',
                          style: theme.textTheme.headlineSmall,
                        ),
                        Text(
                          '${course.code} · ${course.title} · ${course.term}',
                          style: theme.textTheme.titleMedium,
                        ),
                        FilledButton.icon(
                          onPressed: () => _edit(course),
                          icon: const Icon(Icons.add),
                          label: const Text('Add resource'),
                        ),
                        const SizedBox(height: 4),
                      ],
                    ),
                  ),
                  if (data.items.isEmpty)
                    sectionBox(
                      const AppEmptyState(
                        title: 'No resources yet',
                        message:
                            'Save a reading link or a note for this course.',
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
                                      label: const Text('Open link'),
                                    ),
                                  TextButton.icon(
                                    onPressed: () => _edit(course, item: item),
                                    icon: const Icon(Icons.edit_outlined),
                                    label: const Text('Edit'),
                                  ),
                                  IconButton(
                                    tooltip: 'Archive resource',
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
