import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/app_strings.dart';
import '../core/theme/app_theme.dart';
import '../features/personal/application/project_providers.dart';
import '../features/shared/calendar/domain/calendar.dart';
import '../features/shared/planning/domain/planning_document.dart';
import '../features/shared/settings/application/account_settings_view_model.dart';
import '../features/shared/settings/application/personal_today_provider.dart';
import '../features/shared/settings/presentation/language_menu.dart';
import '../features/shared/tasks/application/task_providers.dart';
import '../features/shared/tasks/domain/task.dart';
import '../features/shared/tasks/domain/task_mode.dart';
import '../features/shared/tasks/presentation/task_navigation.dart';
import 'routing/app_routes.dart';
import 'routing/navigation_controller.dart';

part 'planner_tasks.dart';
part 'planner_tools.dart';

const _gutter = 22.0;
const _tones = [
  Color(0xffff65ae),
  Color(0xff9260ff),
  Color(0xffff8941),
  Color(0xff269cfa),
  Color(0xff00ad9b),
];
const _symbols = [
  Icons.work_rounded,
  Icons.shopping_bag_rounded,
  Icons.menu_book_rounded,
  Icons.home_rounded,
  Icons.favorite_rounded,
];
String _iso(DateTime day) => day.toIso8601String().substring(0, 10);
double _ratio(List<Task> tasks) =>
    tasks.isEmpty ? 0 : tasks.where((t) => t.isCompleted).length / tasks.length;

class _Plan {
  _Plan(this.tasks, this.projects, this.today, this.zone);
  final List<Task> tasks;
  final Map<String, ProjectDocument> projects;
  final String today, zone;
  DateTime? local(DateTime? instant) =>
      instant == null ? null : CalendarCalculator.local(instant, zone);
  String? deadline(Task t) =>
      t.dueDate ?? (t.dueAt == null ? null : _iso(local(t.dueAt)!));
  String? scheduled(Task t) =>
      t.startsAt == null ? null : _iso(local(t.startsAt)!);
  bool on(Task t, String date) {
    final due = deadline(t), start = scheduled(t);
    return due == date ||
        start == date ||
        (start == null && due == null && date == today);
  }

  String group(Task t, BuildContext context) =>
      projects[t.projectId]?.title ??
      t.category ??
      context.tr(t.isAssignment ? 'Assignments' : 'General');
  int tone(Task t, BuildContext context) {
    final icon = projects[t.projectId]?.symbol;
    if (icon != null) return icon;
    return switch (group(t, context).toLowerCase()) {
      'daily study' || 'study' || 'assignments' => 2,
      'shopping' => 1,
      'family' => 4,
      'home' => 3,
      _ => 0,
    };
  }
}

final _planProvider = Provider.autoDispose<AsyncValue<_Plan>>((ref) {
  final lists = [
    for (final mode in TaskMode.values) ref.watch(tasksProvider(mode)),
  ];
  final projects =
      ref.watch(personalProjectsProvider).asData?.value ??
      const <ProjectDocument>[];
  final today = ref.watch(personalTodayProvider);
  final zone =
      ref.watch(accountSettingsStateProvider).asData?.value.settings.timeZone ??
      'UTC';
  for (final list in lists) {
    if (list.hasError) return AsyncError(list.error!, list.stackTrace!);
    if (!list.hasValue) return const AsyncLoading();
  }
  if (today == null) return const AsyncLoading();
  return AsyncData(
    _Plan(
      [for (final list in lists) ...list.requireValue],
      {for (final p in projects) p.metadata.id: p},
      today,
      zone,
    ),
  );
});

void _refresh(WidgetRef ref) {
  for (final mode in TaskMode.values) {
    ref.invalidate(tasksProvider(mode));
  }
  ref.invalidate(personalProjectsProvider);
}

class _PlannerData extends ConsumerWidget {
  const _PlannerData(this.builder);
  final Widget Function(_Plan) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(_planProvider)
      .when(
        data: builder,
        loading: () => const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, _) => SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(context.tr("Could not load tasks.")),
                TextButton(
                  onPressed: () => _refresh(ref),
                  child: Text(context.tr("Retry")),
                ),
              ],
            ),
          ),
        ),
      );
}

class PlannerHome extends ConsumerWidget {
  const PlannerHome({required this.navigation, super.key});
  final NavigationController navigation;
  @override
  Widget build(BuildContext context, WidgetRef ref) => _PlannerData((plan) {
    final type = Theme.of(context).textTheme;
    final today = plan.tasks.where((t) => plan.on(t, plan.today)).toList();
    final active = plan.tasks
        .where((t) => t.status == TaskStatus.inProgress)
        .toList();
    final groups = <(String?, String), List<Task>>{};
    for (final task in plan.tasks) {
      (groups[(task.projectId, plan.group(task, context))] ??= []).add(task);
    }
    final sections = groups.entries.toList(growable: false);
    final user = navigation.preferences?.state.settings.displayName;
    return SliverPadding(
      padding: const EdgeInsets.only(top: 22, bottom: 44),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _gutter),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ClipOval(
                        child: ColoredBox(
                          color: const Color(0xff14a0bd),
                          child: SizedBox.square(
                            dimension: 50,
                            child: Transform.scale(
                              scale: 1.9,
                              alignment: const Alignment(0, -.67),
                              child: Image.asset(
                                'assets/branding/planner.png',
                                excludeFromSemantics: true,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(context.tr("Hello!"), style: type.bodyMedium),
                            Text(
                              user == null ||
                                      user == 'Tarteeb user' ||
                                      user.trim().isEmpty
                                  ? 'Tarteeb'
                                  : user,
                              style: type.titleLarge,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      _Bell(plan),
                    ],
                  ),
                  const SizedBox(height: 23),
                  _Summary(tasks: today, refresh: () => _refresh(ref)),
                  _Section(context.tr("In Progress"), active.length),
                ],
              ),
            ),
          ),
          if (active.isNotEmpty)
            SliverToBoxAdapter(
              child: SizedBox(
                height:
                    108 +
                    MediaQuery.textScalerOf(context).scale(22) * 1.12 +
                    (MediaQuery.textScalerOf(context).scale(16) - 16) * 3,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: _gutter),
                  scrollDirection: Axis.horizontal,
                  itemCount: active.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (context, i) => _ActiveCard(active[i], plan, i),
                ),
              ),
            )
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: _gutter),
                child: _Tile(
                  onTap: () => context.go('/personal/tasks'),
                  child: Row(
                    children: [
                      const _Symbol(1),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          context.tr("Choose a task to start working on."),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _gutter),
              child: _Section(context.tr("Task Groups"), groups.length),
            ),
          ),
          if (groups.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: _gutter),
                child: OutlinedButton.icon(
                  onPressed: () => context.go('/personal/tasks/new'),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.tr("Add Task")),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: _gutter),
            sliver: SliverList.builder(
              itemCount: groups.length,
              itemBuilder: (context, i) {
                final group = sections[i];
                final tasks = group.value;
                final tone = plan.tone(tasks.first, context);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _Tile(
                    onTap: () => _taskSheet(context, plan, group.key.$2, tasks),
                    child: Row(
                      children: [
                        _Symbol(tone),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                group.key.$2,
                                style: type.titleMedium!.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                context.tr(
                                  tasks.length == 1 ? "1 task" : "{0} tasks",
                                  [tasks.length],
                                ),
                                style: type.bodySmall!.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _Ring(_ratio(tasks), _tones[tone]),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  });
}

class _Summary extends StatelessWidget {
  const _Summary({required this.tasks, required this.refresh});
  final List<Task> tasks;
  final VoidCallback refresh;
  @override
  Widget build(BuildContext context) {
    final ratio = _ratio(tasks);
    final type = Theme.of(context).textTheme;
    final remaining = tasks.where((t) => !t.isCompleted).length;
    final message = tasks.isEmpty
        ? context.tr("Your day is clear")
        : remaining == 0
        ? context.tr("All done for today!")
        : remaining == 1
        ? context.tr("One task left today")
        : context.tr("{0} tasks left today", [remaining]);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.action,
        borderRadius: BorderRadius.circular(25),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1f6035e9),
            blurRadius: 26,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(22, 24, 38, 22),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message,
                        style: type.titleMedium!.copyWith(
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xffeee9ff),
                          foregroundColor: AppTheme.action,
                          textStyle: type.labelLarge,
                          minimumSize: const Size(112, 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => context.go('/personal/tasks'),
                        child: Text(context.tr("View Tasks")),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _Ring(ratio, Colors.white, large: true),
              ],
            ),
          ),
          PositionedDirectional(
            top: 1,
            end: 1,
            child: PopupMenuButton<String>(
              tooltip: context.tr("More options"),
              icon: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0x4dffffff),
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
                child: Icon(
                  Icons.more_horiz_rounded,
                  size: 21,
                  color: Colors.white,
                ),
              ),
              onSelected: (value) {
                if (value == 'refresh') {
                  refresh();
                } else {
                  context.go(value);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'refresh',
                  child: Text(context.tr("Refresh")),
                ),
                PopupMenuItem(
                  value: '/personal/search',
                  child: Text(context.tr("Search")),
                ),
                PopupMenuItem(
                  value: '/personal/summary',
                  child: Text(context.tr("Summary")),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring(this.value, this.color, {this.large = false});
  final double value;
  final Color color;
  final bool large;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: large ? 80 : 44,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CircularProgressIndicator(
          value: value,
          color: color,
          strokeCap: StrokeCap.round,
          strokeWidth: large ? 8 : 3.5,
          strokeAlign: -1,
          backgroundColor: color.withValues(alpha: .26),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: FittedBox(
              child: Text(
                '${(value * 100).round()}%',
                style: TextStyle(
                  fontSize: large ? 16 : 11,
                  fontWeight: FontWeight.w600,
                  color: large ? Colors.white : null,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.count);
  final String title;
  final int count;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 26, bottom: 14),
      child: Row(
        children: [
          Flexible(child: Text(title, style: theme.textTheme.titleLarge)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              '$count',
              style: theme.textTheme.labelSmall!.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Symbol extends StatelessWidget {
  const _Symbol(this.index, {this.size = 38});
  final int index;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: _tones[index].withValues(alpha: .17),
      borderRadius: BorderRadius.circular(size * .26),
    ),
    child: Icon(_symbols[index], size: size * .56, color: _tones[index]),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child, required this.onTap, this.fill});
  final Widget child;
  final VoidCallback onTap;
  final Color? fill;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0c433079),
          blurRadius: 22,
          offset: Offset(0, 7),
        ),
      ],
    ),
    child: Material(
      borderRadius: BorderRadius.circular(18),
      color: fill ?? Theme.of(context).colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(15), child: child),
      ),
    ),
  );
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard(this.task, this.plan, this.index);
  final Task task;
  final _Plan plan;
  final int index;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = [
      const Color(0xff118eff),
      const Color(0xffff8050),
      const Color(0xff9565ff),
    ];
    final tone = colors[index % colors.length];
    final checklist = task.checklist;
    return SizedBox(
      width: MediaQuery.textScalerOf(context).scale(16) * 2 + 184,
      child: _Tile(
        fill: Color.alphaBlend(
          tone.withValues(
            alpha: theme.brightness == Brightness.dark ? .22 : .115,
          ),
          theme.colorScheme.surfaceContainerLow,
        ),
        onTap: () => context.go(TaskNavigation.detail(task.mode, task.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    plan.group(task, context),
                    style: theme.textTheme.bodySmall!.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _Symbol(plan.tone(task, context), size: 26),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              task.title,
              style: theme.textTheme.titleMedium!.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const Spacer(),
            LinearProgressIndicator(
              minHeight: 7,
              backgroundColor: Colors.white70,
              color: tone,
              value: checklist.items.isEmpty
                  ? .5
                  : checklist.completed / checklist.items.length,
              semanticsLabel: checklist.items.isEmpty
                  ? context.tr("In progress")
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
