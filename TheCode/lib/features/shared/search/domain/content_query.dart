import '../../../../core/domain/field_validation.dart';
import '../../tasks/domain/task.dart';
import '../../tasks/domain/task_mode.dart';

/// Applied search state is serializable in a local navigation URL.
class ContentQuery {
  const ContentQuery({
    this.text = '',
    this.mode,
    this.status,
    this.priority,
    this.from,
    this.until,
  });

  final String text;
  final TaskMode? mode;
  final TaskStatus? status;
  final TaskPriority? priority;
  final String? from, until;

  String? get error {
    if (text.length > 200) return 'Use no more than 200 search characters.';
    if (from != null && validateDate(from, required: true) != null ||
        until != null && validateDate(until, required: true) != null) {
      return 'Enter valid dates as YYYY-MM-DD.';
    }
    if (from != null && until != null && from!.compareTo(until!) > 0) {
      return 'The end date must be on or after the start date.';
    }
    return null;
  }

  Map<String, String> get parameters => {
    if (text.trim().isNotEmpty) 'q': text.trim(),
    'mode': mode?.name ?? 'all',
    if (status != null) 'status': status!.name,
    if (priority != null) 'priority': priority!.name,
    'from': ?from,
    'until': ?until,
  };

  String location(TaskMode workspace) => Uri(
    path: '/${workspace.name}/search',
    queryParameters: parameters,
  ).toString();

  factory ContentQuery.parse(Map<String, String> values, TaskMode workspace) {
    T? option<T extends Enum>(List<T> options, String? value) {
      for (final option in options) {
        if (option.name == value) return option;
      }
      return null;
    }

    return ContentQuery(
      text: values['q'] ?? '',
      mode: values['mode'] == 'all'
          ? null
          : option(TaskMode.values, values['mode']) ?? workspace,
      status: option(TaskStatus.values, values['status']),
      priority: option(TaskPriority.values, values['priority']),
      from: values['from']?.isEmpty == true ? null : values['from'],
      until: values['until']?.isEmpty == true ? null : values['until'],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ContentQuery &&
      text == other.text &&
      mode == other.mode &&
      status == other.status &&
      priority == other.priority &&
      from == other.from &&
      until == other.until;
  @override
  int get hashCode => Object.hash(text, mode, status, priority, from, until);
}
