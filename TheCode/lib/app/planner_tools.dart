part of 'planner.dart';

class PlannerTools extends StatelessWidget {
  const PlannerTools({
    required this.navigation,
    required this.workspaceLabel,
    super.key,
  });
  final NavigationController navigation;
  final String workspaceLabel;
  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final tools = {
      'Planning': [
        ('Search', Icons.search_rounded, '/personal/search'),
        ('Calendar', Icons.calendar_month_rounded, '/personal/calendar'),
        ('Planner', Icons.today_rounded, '/personal/planner'),
        ('Upcoming', Icons.event_available_rounded, '/personal/upcoming'),
        ('Focus timer', Icons.timer_rounded, '/personal/focus'),
        ('Quick notes', Icons.sticky_note_2_rounded, '/personal/notes'),
        (
          'Suggested order',
          Icons.format_list_numbered_rounded,
          '/personal/suggested-order',
        ),
        ('Eisenhower matrix', Icons.grid_view_rounded, '/personal/eisenhower'),
      ],
      'Progress': [
        ('Goals', Icons.flag_rounded, '/personal/goals'),
        ('Habits', Icons.check_circle_rounded, '/personal/habits'),
        ('Routines', Icons.autorenew_rounded, '/personal/routines'),
        ('Summary', Icons.insights_rounded, '/personal/summary'),
      ],
      'Study': [
        ('Courses', Icons.school_rounded, '/campus/courses'),
        ('Assignments', Icons.assignment_rounded, '/campus/assignments'),
        ('Timetable', Icons.schedule_rounded, '/campus/classes'),
        ('Exams', Icons.quiz_rounded, '/campus/exams'),
        ('Study slots', Icons.menu_book_rounded, '/campus/study-slots'),
        ('Reminders', Icons.notifications_rounded, '/campus/reminders'),
        ('Resources', Icons.bookmarks_rounded, '/campus/resources'),
        ('GPA', Icons.calculate_rounded, '/campus/gpa'),
        ('Study calendar', Icons.calendar_today_rounded, '/campus/calendar'),
        ('Study focus', Icons.hourglass_top_rounded, '/campus/focus'),
        ('Study summary', Icons.bar_chart_rounded, '/campus/summary'),
        ('Assignment order', Icons.sort_rounded, '/campus/task-order'),
      ],
    };
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 50),
      sliver: SliverList.list(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(context.tr("Tools"), style: type.headlineSmall),
              ),
              const LanguageMenu(),
              if (navigation.preferences != null)
                IconButton(
                  tooltip: context.tr("Preferences"),
                  icon: const Icon(Icons.settings_rounded),
                  onPressed: () => context.go(AppRoutes.preferencesPath),
                ),
            ],
          ),
          if (navigation.preferences == null)
            Text(context.tr(workspaceLabel), style: type.bodySmall),
          for (final section in tools.entries) ...[
            _Section(context.tr(section.key), section.value.length),
            LayoutBuilder(
              builder: (context, box) {
                final cols =
                    (box.maxWidth / MediaQuery.textScalerOf(context).scale(150))
                        .floor()
                        .clamp(1, 4);
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final (label, icon, path) in section.value)
                      SizedBox(
                        width: (box.maxWidth - 12 * (cols - 1)) / cols,
                        child: _Tile(
                          onTap: () => context.go(path),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                icon,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(height: 10),
                              Text(context.tr(label), style: type.labelLarge),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: 26),
          OutlinedButton.icon(
            onPressed: navigation.busy ? null : navigation.signOut,
            icon: const Icon(Icons.logout_rounded),
            label: Text(context.tr("Sign out")),
          ),
        ],
      ),
    );
  }
}
