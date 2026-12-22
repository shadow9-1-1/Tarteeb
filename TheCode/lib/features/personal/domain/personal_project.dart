import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_deadline.dart';
import '../../shared/tasks/domain/task_mode.dart';

/// A null project represents tasks without an available project. Retaining them
/// here allows an obsolete link to be cleared even if its project is archived.
class ProjectGroup {
  ProjectGroup(this.project, List<Task> members, this.overdue)
    : tasks = List.unmodifiable(members);
  final ProjectDocument? project;
  final List<Task> tasks;
  final int overdue;
  int get completed => tasks.where((t) => t.isCompleted).length;
  String get title => project?.title ?? 'Unassigned tasks';
  String get summary => tasks.isEmpty
      ? 'No tasks yet'
      : '$completed of ${tasks.length} complete · $overdue overdue';
}

class PersonalProjects {
  PersonalProjects({
    required Iterable<ProjectDocument> projects,
    required Iterable<Task> tasks,
    required this.now,
    required this.zone,
  }) {
    final active = projects.where((p) => !p.archived).toList()
      ..sort((a, b) {
        final order = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        return order != 0 ? order : a.metadata.id.compareTo(b.metadata.id);
      });
    final members = {
      for (final project in active) project.metadata.id: <Task>[],
    };
    final unassigned = <Task>[];
    for (final task in tasks) {
      if (task.mode == TaskMode.personal) {
        (members[task.projectId] ?? unassigned).add(
          task.onDay(TaskDeadline.dateKey(today)),
        );
      }
    }
    ProjectGroup group(ProjectDocument? project, List<Task> entries) {
      entries.sort((a, b) {
        if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
        final date = (dueDay(a) ?? 'z').compareTo(dueDay(b) ?? 'z');
        if (date != 0) return date;
        final title = a.title.compareTo(b.title);
        return title != 0 ? title : a.id.compareTo(b.id);
      });
      return ProjectGroup(project, entries, entries.where(isOverdue).length);
    }

    groups = List.unmodifiable([
      for (final project in active)
        group(project, members[project.metadata.id]!),
      if (unassigned.isNotEmpty) group(null, unassigned),
    ]);
  }

  final DateTime now;
  final String zone;
  late final List<ProjectGroup> groups;
  late final DateTime today = CalendarCalculator.local(now, zone);

  String? dueDay(Task task) =>
      task.dueDate ??
      (task.dueAt == null
          ? null
          : TaskDeadline.dateKey(CalendarCalculator.local(task.dueAt!, zone)));

  bool isOverdue(Task task) =>
      TaskDeadline.isOverdue(task, now: now, today: today);
}
