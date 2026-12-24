part of 'planner.dart';

class PlannerTasks extends StatefulWidget {
  const PlannerTasks({super.key});
  @override
  State<PlannerTasks> createState() => _PlannerTasksState();
}

class _PlannerTasksState extends State<PlannerTasks> {
  DateTime? _selected;
  bool _all = false;
  TaskStatus? _status;
  Future<void> _pick(DateTime day) async {
    final date = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (date != null && mounted) {
      setState(() {
        _selected = date;
        _all = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => _PlannerData((plan) {
    final day = _selected ?? DateTime.parse(plan.today);
    final local = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final tasks = plan.tasks
        .where(
          (t) =>
              (_all || plan.on(t, _iso(day))) &&
              (_status == null || t.status == _status),
        )
        .toList();
    final locale = Localizations.localeOf(context).languageCode;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 14),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: context.tr("Home"),
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => context.go('/personal'),
                      ),
                      Expanded(
                        child: TextButton(
                          onPressed: () => _pick(day),
                          child: Text(
                            _all
                                ? context.tr("All Tasks")
                                : _iso(day) == plan.today
                                ? context.tr("Today’s Tasks")
                                : local.formatShortDate(day),
                            style: theme.textTheme.titleLarge,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      _Bell(plan),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                GestureDetector(
                  onHorizontalDragEnd: (event) {
                    final delta =
                        ((event.primaryVelocity ?? 0) > 0 ? -5 : 5) *
                        (Directionality.of(context) == TextDirection.rtl
                            ? -1
                            : 1);
                    setState(() {
                      _selected = DateUtils.addDaysToDate(day, delta);
                      _all = false;
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        for (var i = -2; i <= 2; i++)
                          Expanded(
                            child: Builder(
                              builder: (context) {
                                final date = DateUtils.addDaysToDate(day, i);
                                final selected = i == 0 && !_all;
                                final color = selected
                                    ? Colors.white
                                    : c.onSurface;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  child: Semantics(
                                    selected: selected,
                                    label: local.formatFullDate(date),
                                    button: true,
                                    excludeSemantics: true,
                                    child: Material(
                                      elevation: selected ? 5 : 2,
                                      shadowColor: selected
                                          ? AppTheme.action.withValues(
                                              alpha: .4,
                                            )
                                          : const Color(0x19443772),
                                      color: selected
                                          ? AppTheme.action
                                          : c.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(17),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        onTap: () => setState(() {
                                          _selected = date;
                                          _all = false;
                                        }),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                            horizontal: 3,
                                          ),
                                          child: Column(
                                            children: [
                                              FittedBox(
                                                child: Text(
                                                  DateFormat.MMM(locale)
                                                      .format(date),
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall!
                                                      .copyWith(color: color),
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              FittedBox(
                                                child: Text(
                                                  local.formatDecimal(date.day),
                                                  style: theme
                                                      .textTheme
                                                      .titleLarge!
                                                      .copyWith(color: color),
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              FittedBox(
                                                child: Text(
                                                  DateFormat.E(locale)
                                                      .format(date),
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall!
                                                      .copyWith(color: color),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: _gutter),
                  child: Row(
                    children: [
                      for (final status in [null, ...TaskStatus.values])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 10),
                          child: ChoiceChip(
                            showCheckmark: false,
                            backgroundColor: c.primaryContainer,
                            selectedColor: c.primary,
                            label: Text(
                              context.tr(status?.label ?? "All"),
                              style: theme.textTheme.labelLarge!.copyWith(
                                color: status == _status
                                    ? c.onPrimary
                                    : c.primary,
                              ),
                            ),
                            selected: status == _status,
                            onSelected: (_) => setState(() => _status = status),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      TextButton.icon(
                        onPressed: () => _pick(day),
                        icon: const Icon(Icons.date_range_rounded),
                        label: Text(context.tr("Pick date")),
                      ),

                      TextButton(
                        onPressed: () => setState(() {
                          _all = !_all;
                          _selected = null;
                        }),
                        child: Text(context.tr(_all ? "Today" : "All dates")),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (tasks.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 38,
                    color: c.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.tr("No tasks to show"),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(_gutter, 0, _gutter, 40),
          sliver: SliverList.builder(
            itemCount: tasks.length,
            itemBuilder: (_, i) => _TaskCard(
              plan,
              tasks[i],
              showDate: _all,
              selectedDay: _all ? null : _iso(day),
            ),
          ),
        ),
      ],
    );
  });
}

class _TaskCard extends StatelessWidget {
  const _TaskCard(
    this.plan,
    this.task, {
    this.showDate = false,
    this.selectedDay,
    this.onTap,
  });
  final _Plan plan;
  final Task task;
  final bool showDate;
  final String? selectedDay;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final tone = switch (task.status) {
      TaskStatus.toDo => const Color(0xff006dbf),
      TaskStatus.inProgress => const Color(0xffb33912),
      TaskStatus.completed => AppTheme.action,
    };
    final due = plan.deadline(task);
    final useStart =
        task.startsAt != null &&
        (due == null || selectedDay == plan.scheduled(task));
    final when = plan.local(useStart ? task.startsAt : task.dueAt);
    final day = useStart ? plan.scheduled(task) : due;
    final schedule = [
      if (day != null && (showDate || when == null))
        MaterialLocalizations.of(context).formatShortDate(DateTime.parse(day)),
      if (when != null) context.displayTime(when),
      if (day == null) context.tr("Anytime"),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: _Tile(
        onTap:
            onTap ??
            () => context.go(TaskNavigation.detail(task.mode, task.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    plan.group(task, context),
                    style: type.bodySmall!.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
                _Symbol(plan.tone(task, context), size: 25),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    task.title,
                    style: type.titleMedium!.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TaskCompletionControl(task: task, compact: true),
              ],
            ),
            if (task.checklist.items.isNotEmpty)
              Text(
                context.feedback(
                  task.isAssignment
                      ? task.checklist.subtaskProgress
                      : task.checklist.progressLabel,
                ),
              ),
            TaskOverdueIndicator(task: task),
            TaskStatusFeedback(task: task),
            const SizedBox(height: 9),
            Row(
              children: [
                Icon(
                  Icons.access_time_filled_rounded,
                  size: 16,
                  color: c.primary.withValues(alpha: .62),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    schedule,
                    style: type.bodySmall!.copyWith(color: c.primary),
                  ),
                ),
                Flexible(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: tone.withValues(alpha: .13),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Text(
                        context.tr(task.status.label),
                        style: type.labelSmall!.copyWith(
                          color: c.brightness == Brightness.dark
                              ? Colors.white
                              : tone,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _taskSheet(
  BuildContext context,
  _Plan plan,
  String title,
  List<Task> tasks,
) async {
  final task = await showModalBottomSheet<Task>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * .72,
        ),
        child: ListView.builder(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          itemCount: tasks.length + 1,
          itemBuilder: (_, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(sheet).textTheme.titleLarge),
                    if (tasks.isEmpty)
                      Text(context.tr("No upcoming deadlines.")),
                  ],
                ),
              );
            }
            return _TaskCard(
              plan,
              tasks[i - 1],
              showDate: true,
              onTap: () => Navigator.pop(sheet, tasks[i - 1]),
            );
          },
        ),
      ),
    ),
  );
  if (context.mounted && task != null) {
    context.go(TaskNavigation.detail(task.mode, task.id));
  }
}

class _Bell extends StatelessWidget {
  const _Bell(this.plan);
  final _Plan plan;
  @override
  Widget build(BuildContext context) {
    final upcoming =
        plan.tasks
            .where((t) => !t.isCompleted && plan.deadline(t) != null)
            .toList()
          ..sort((a, b) => plan.deadline(a)!.compareTo(plan.deadline(b)!));
    return IconButton(
      tooltip: context.tr("Deadlines"),
      onPressed: () =>
          _taskSheet(context, plan, context.tr("Deadlines"), upcoming),
      icon: Badge(
        isLabelVisible: upcoming.isNotEmpty,
        backgroundColor: Theme.of(context).colorScheme.primary,
        smallSize: 9,
        child: const Icon(Icons.notifications_rounded, size: 26),
      ),
    );
  }
}
