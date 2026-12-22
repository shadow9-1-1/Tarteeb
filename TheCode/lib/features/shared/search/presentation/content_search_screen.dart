import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/lazy_sections.dart';
import '../../../../core/widgets/repository_state_view.dart';
import '../../planning/domain/planning_document.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/presentation/task_navigation.dart';
import '../application/content_search_view_model.dart';
import '../domain/content_query.dart';
import '../domain/content_search.dart';
import 'content_filter_form.dart';

class ContentSearchScreen extends ConsumerStatefulWidget {
  const ContentSearchScreen({
    required this.workspace,
    required this.query,
    super.key,
  });
  final TaskMode workspace;
  final ContentQuery query;
  @override
  ConsumerState<ContentSearchScreen> createState() =>
      _ContentSearchScreenState();
}

class _ContentSearchScreenState extends ConsumerState<ContentSearchScreen>
    with WidgetsBindingObserver {
  int _reset = 0;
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

  void _refresh() => refreshContentSearch(ref, widget.query);
  void _apply(ContentQuery query) =>
      context.go(query.location(widget.workspace));
  void _clear() {
    setState(() => _reset++);
    _apply(ContentQuery(mode: widget.workspace));
  }

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      sectionBox(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Search and filter',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            ContentFilterForm(
              key: ValueKey((widget.query, _reset)),
              query: widget.query,
              onApply: _apply,
              onClear: _clear,
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh results'),
              ),
            ),
          ],
        ),
      ),
      if (widget.query.error == null)
        RepositoryStateView(
          sliver: true,
          state: ref.watch(contentSearchViewModelProvider(widget.query)),
          loadingLabel: 'Searching your content',
          errorMessage: 'Your content could not be searched. Please retry.',
          onRetry: _refresh,
          builder: (results) => SliverMainAxisGroup(
            slivers: [
              sectionBox(
                Text(
                  '${results.length} ${results.length == 1 ? 'result' : 'results'}',
                  semanticsLabel: '${results.length} search results',
                ),
              ),
              if (results.isEmpty)
                sectionBox(
                  AppEmptyState(
                    title: 'No matching content',
                    message: 'Try different words or clear the filters.',
                    actionLabel: 'Clear filters',
                    onAction: _clear,
                  ),
                ),
              LazySectionRows(
                count: results.length,
                builder: (context, index) =>
                    _ResultCard(result: results[index]),
              ),
            ],
          ),
        ),
      sectionBox(const SizedBox(height: 24)),
    ],
  );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});
  final ContentResult result;
  @override
  Widget build(BuildContext context) {
    final document = result.document;
    final path = switch (document) {
      TaskDocument d => TaskNavigation.detail(result.mode, d.metadata.id),
      CourseDocument d =>
        '/campus/courses/${Uri.encodeComponent(d.metadata.id)}',
      MeetingDocument d => '/campus/courses/${Uri.encodeComponent(d.courseId)}',
      CourseResourceDocument d =>
        '/campus/resources/${Uri.encodeComponent(d.courseId)}',
      HabitDocument() => '/personal/habits',
      GoalDocument() => '/personal/goals',
      ProjectDocument() => '/personal/projects',
      QuickNoteDocument() => '/personal/notes',
      RoutineDocument() => '/personal/routines',
      FocusDocument() => '/${result.mode.name}/focus',
      CalendarDocument() => '/${result.mode.name}/calendar',
      UserDocument() => throw StateError('Profiles are not searchable.'),
    };
    return Card(
      child: ListTile(
        title: Text(result.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${result.mode == TaskMode.campus ? 'Campus' : 'Personal'} · ${result.kindLabel}',
            ),
            if (document is TaskDocument)
              Text(
                '${document.status.label} · ${document.priority.label} priority',
              ),
            if (result.dateLabel.isNotEmpty) Text(result.dateLabel),
            if (result.detail.isNotEmpty)
              Text(result.detail, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(path),
      ),
    );
  }
}
