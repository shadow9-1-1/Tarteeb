import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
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
              context.tr("Search and filter"),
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
                label: Text(context.tr("Refresh results")),
              ),
            ),
          ],
        ),
      ),
      if (widget.query.error == null)
        RepositoryStateView(
          sliver: true,
          state: ref.watch(contentSearchViewModelProvider(widget.query)),
          loadingLabel: context.tr("Searching your content"),
          errorMessage: context.tr(
            "Your content could not be searched. Please retry.",
          ),
          onRetry: _refresh,
          builder: (results) => SliverMainAxisGroup(
            slivers: [
              sectionBox(
                Text(
                  '${results.length} ${context.tr(results.length == 1 ? 'result' : 'results')}',
                  semanticsLabel: context.tr("{0} search results", [
                    results.length,
                  ]),
                ),
              ),
              if (results.isEmpty)
                sectionBox(
                  AppEmptyState(
                    title: context.tr("No matching content"),
                    message: context.tr(
                      "Try different words or clear the filters.",
                    ),
                    actionLabel: context.tr("Clear filters"),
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
      UserDocument() => throw StateError(
        context.tr("Profiles are not searchable."),
      ),
    };
    final title = switch (document) {
      FocusDocument() ||
      CourseResourceDocument(url: null) => context.tr(result.title),
      _ => result.title,
    };
    // Localize only the generated prefix. The remaining detail is user text.
    final detail = switch (document) {
      RoutineDocument() => context.tr(result.detail),
      MeetingDocument d => result.detail.replaceFirst(
        d.meetingKind.name,
        context.tr(d.meetingKind.name),
      ),
      FocusDocument d => result.detail.replaceFirst(
        '${d.durationSeconds ~/ 60} minutes',
        context.tr('{0} minutes', [d.durationSeconds ~/ 60]),
      ),
      _ => result.detail,
    };
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    String weekday(int day) => context.tr(weekdays[day - 1]);
    final date = switch (document) {
      MeetingDocument d => context.tr('{0} · {1} to {2}', [
        weekday(d.weekday),
        context.displayDate(d.validFrom),
        context.displayDate(d.validUntil),
      ]),
      HabitDocument d => context.tr('{0} · From {1}', [
        d.weekdays.map(weekday).join(context.arabic ? '، ' : ', '),
        context.displayDate(d.startDate),
      ]),
      FocusDocument() => context.displayDate(result.dateLabel),
      _ => context.feedback(result.dateLabel),
    };
    return Card(
      child: ListTile(
        title: Text(title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${result.mode == TaskMode.campus ? context.tr("Campus") : context.tr("Personal")} · ${context.tr(result.kindLabel)}',
            ),
            if (document is TaskDocument)
              Text(
                context.tr("{0} · {1} priority", [
                  context.tr(document.status.label),
                  context.tr(document.priority.label),
                ]),
              ),
            if (date.isNotEmpty) Text(date),
            if (detail.isNotEmpty)
              Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(path),
      ),
    );
  }
}
