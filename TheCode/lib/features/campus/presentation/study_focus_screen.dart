import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/focus/presentation/focus_screen.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/study_focus.dart';

class StudyFocusScreen extends ConsumerWidget {
  const StudyFocusScreen({required this.id, super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveDashboardEnabledProvider);
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () {
                  if (GoRouterState.of(context).extra == 'study' &&
                      context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/campus/courses');
                  }
                },
                icon: const Icon(Icons.arrow_back),
                label: Text(context.tr("Back to courses")),
              ),
              if (live)
                TextButton(
                  onPressed: () => ref.invalidate(studyFocusProvider(id)),
                  child: Text(context.tr("Refresh study session")),
                ),
              TextButton(
                onPressed: () => context.go('/campus/focus'),
                child: Text(context.tr("Regular timer")),
              ),
            ],
          ),
        ),
        if (!live)
          sectionBox(
            Text(context.tr("Sign in to open a scheduled study session.")),
          )
        else
          RepositoryStateView(
            sliver: true,
            state: ref.watch(studyFocusProvider(id)),
            loadingLabel: context.tr("Loading study session"),
            errorMessage: context.tr("Could not load this study session."),
            onRetry: () => ref.invalidate(studyFocusProvider(id)),
            builder: (study) => study == null
                ? sectionBox(
                    AppEmptyState(
                      title: context.tr("Study session unavailable"),
                      message: context.tr(
                        "Choose a saved session from an active course.",
                      ),
                    ),
                  )
                : FocusScreen(mode: TaskMode.campus, study: study),
          ),
      ],
    );
  }
}
