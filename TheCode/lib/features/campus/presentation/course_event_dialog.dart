import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/domain/field_validation.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/dashboard/domain/dashboard.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/calendar/presentation/schedule_span.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/timetable_providers.dart';
import '../domain/course_event_form.dart';
import '../domain/meeting_form.dart';
import '../domain/study_slots.dart';
import 'schedule_warnings.dart';

class CourseEventDialog extends ConsumerStatefulWidget {
  const CourseEventDialog({
    required this.course,
    required this.zone,
    required this.now,
    required this.study,
    this.suggestion,
    super.key,
  }) : assert(study || suggestion == null);

  final CourseDocument course;
  final String zone;
  final DateTime now;
  final bool study;
  final StudySlot? suggestion;

  @override
  ConsumerState<CourseEventDialog> createState() => _CourseEventDialogState();
}

class _CourseEventDialogState extends ConsumerState<CourseEventDialog> {
  String get _name => widget.study ? 'study session' : 'exam';
  static const _mode = TaskMode.campus;
  final _inputs = {
    for (final field in CourseEventField.values) field: TextEditingController(),
  };
  final _keys = {
    for (final field in CourseEventField.values) field: GlobalKey(),
  };
  final _banner = GlobalKey();
  late final _repository = ref.read(calendarEvents.repository);
  Map<CourseEventField, String> _errors = {};
  CalendarDocument? _submitted;
  String? _message;
  bool _busy = false, _uncertain = false;
  bool get _enabled => !_busy && !_uncertain;

  @override
  void initState() {
    super.initState();
    final slot = widget.suggestion;
    if (slot == null) return;
    _inputs[CourseEventField.date]!.text = DashboardCalculator.dateKey(
      slot.start,
    );
    _inputs[CourseEventField.time]!.text = meetingTime(slot.minute);
    _inputs[CourseEventField.duration]!.text = slot.duration.inMinutes
        .toString();
  }

  @override
  void dispose() {
    for (final input in _inputs.values) {
      input.dispose();
    }
    super.dispose();
  }

  CourseEventForm get _draft => CourseEventForm(
    study: widget.study,
    date: _inputs[CourseEventField.date]!.text,
    time: _inputs[CourseEventField.time]!.text,
    duration: _inputs[CourseEventField.duration]!.text,
    location: _inputs[CourseEventField.location]!.text,
    zone: widget.zone,
  );

  void _reveal(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = key.currentContext;
      if (target != null) Scrollable.ensureVisible(target, alignment: 0.4);
    });
  }

  bool _current({bool listen = false}) {
    if (!mounted) return false;
    try {
      final ModeRepository<CalendarDocument> current = listen
          ? ref.watch(calendarEvents.repository)
          : ref.read(calendarEvents.repository);
      return identical(_repository, current);
    } catch (_) {
      return false;
    }
  }

  Future<void> _submit() async {
    if (_busy || !_current()) return;
    final draft = _draft;
    setState(() {
      _errors = draft.errors;
      _message = null;
    });
    if (_errors.isNotEmpty) {
      _reveal(_keys[_errors.keys.first]!);
      return;
    }
    setState(() => _busy = true);
    try {
      if (_uncertain) {
        // A timeout may follow a commit. Resolve this ID before any retry.
        final id = _submitted!.metadata.id;
        final saved = await _repository.fetch(id, _mode);
        if (!mounted || !_current()) return;
        if (saved == null) {
          _uncertain = false;
          _message = context.tr("The {0} was not saved. You can try again.", [
            context.tr(_name),
          ]);
        } else if (mapEquals(saved.fields, _submitted!.fields)) {
          ref.invalidate(calendarEvents.item((_mode, id)));
          ref.invalidate(calendarEvents.list(_mode));
          ref.read(planningRevisionProvider(_mode).notifier).changed();
        } else {
          _message = context.tr(
            "The {0} changed. Close this form and refresh the course.",
            [context.tr(_name)],
          );
        }
      } else {
        final metadata = _submitted?.metadata ?? _repository.newMetadata();
        _submitted = draft.document(metadata, widget.course);
        final event = _submitted!;
        final confirmed = await confirmCampusSchedule(
          context,
          ref,
          (schedule) => schedule.forInterval(
            CalendarEntry(
              id: metadata.id,
              kind: CalendarEntryKind.calendar,
              title: event.title,
              at: event.startsAt,
              until: event.endsAt,
            ),
          ),
          eligible: (records) {
            if (!_current()) return false;
            if (widget.suggestion == null) return true;
            if (records.timeZone != widget.zone ||
                !records.courses.any(
                  (c) =>
                      !c.archived &&
                      c.metadata.id == event.sourceId &&
                      c.code == widget.course.code &&
                      c.term == widget.course.term &&
                      c.title == widget.course.title,
                ) ||
                !event.startsAt.isAfter(ref.read(appClockProvider)())) {
              _message = context.tr(
                "This slot is no longer available. Close the form and choose again.",
              );
              return false;
            }
            return true;
          },
        );
        if (!mounted || !_current()) return;
        if (!confirmed) {
          if (widget.suggestion != null) {
            ref.invalidate(timetableRecordsProvider);
          }
          return;
        }
        final mutation = calendarEvents.mutations(_mode);
        final result = await ref.read(mutation.notifier).create(_submitted!);
        if (!mounted || !_current()) return;
        if (result == null) {
          throw ref.read(mutation).error ??
              StateError(context.tr("Save unavailable"));
        }
      }
      if (mounted && _message == null) {
        Navigator.pop(context, widget.suggestion == null ? null : true);
      }
    } catch (error) {
      if (!mounted) return;
      if (_uncertain) {
        _message = repositoryReadMessage(
          error,
          context.tr("Could not check the {0}. Try again.", [
            context.tr(_name),
          ]),
        );
      } else {
        _uncertain = repositoryFailure(error).writeMayHaveCommitted;
        _message = repositoryWriteMessage(
          error,
          context.tr("Could not save the {0}. Try again.", [context.tr(_name)]),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_message != null) _reveal(_banner);
      }
    }
  }

  void _validateChanges() {
    if (_errors.isNotEmpty || widget.suggestion != null) {
      setState(() {
        if (_errors.isNotEmpty) _errors = _draft.errors;
      });
    }
  }

  Future<void> _pick(CourseEventField field) async {
    final input = _inputs[field]!;
    final value = input.text.trim();
    if (field == CourseEventField.date) {
      final today = DashboardCalculator.local(widget.now, widget.zone);
      final date = await showDatePicker(
        context: context,
        currentDate: today,
        initialDate: validateDate(value, required: true) == null
            ? DateTime.parse(value)
            : today,
        firstDate: DateTime(1),
        lastDate: DateTime(9999, 12, 31),
      );
      if (!mounted || date == null) return;
      input.text = DashboardCalculator.dateKey(date);
    } else {
      final time = await showTimePicker(
        context: context,
        initialTime: validateTime(value, required: true) == null
            ? TimeOfDay(
                hour: int.parse(value.substring(0, 2)),
                minute: int.parse(value.substring(3)),
              )
            : const TimeOfDay(hour: 9, minute: 0),
      );
      if (!mounted || time == null) return;
      input.text = meetingTime(time.hour * 60 + time.minute);
    }
    _validateChanges();
  }

  Widget _field(
    CourseEventField field,
    String label, {
    String? hint,
    IconData? icon,
  }) => KeyedSubtree(
    key: _keys[field],
    child: TextField(
      key: ValueKey('${widget.study ? 'study' : 'exam'}-${field.name}'),
      controller: _inputs[field],
      enabled: _enabled,
      keyboardType: field == CourseEventField.duration
          ? TextInputType.number
          : TextInputType.text,
      textInputAction:
          field ==
              (widget.study
                  ? CourseEventField.duration
                  : CourseEventField.location)
          ? TextInputAction.done
          : TextInputAction.next,
      onChanged: (_) => _validateChanges(),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: context.validation(_errors[field]),
        errorMaxLines: 8,
        suffixIcon: icon == null
            ? null
            : IconButton(
                tooltip: context.tr("Choose {0}", [
                  context.tr(label.toLowerCase()),
                ]),
                icon: Icon(icon),
                onPressed: _enabled ? () => _pick(field) : null,
              ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    ref.watch(calendarEvents.mutations(_mode));
    final course = widget.course;
    if (!_current(listen: true) ||
        _repository.ownerId != course.metadata.ownerId ||
        course.archived) {
      return AlertDialog(
        title: Text(context.tr("Course unavailable")),
        content: Text(context.tr("Choose an active course in this account.")),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr("Close")),
          ),
        ],
      );
    }
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    widget.study
                        ? context.tr("Schedule study session")
                        : context.tr("Add exam"),
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${course.code} · ${course.title}',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text('${course.term} · ${widget.zone}'),
                  ],
                ),
                _field(
                  CourseEventField.date,
                  widget.study
                      ? context.tr("Study date")
                      : context.tr("Exam date"),
                  hint: 'YYYY-MM-DD',
                  icon: Icons.calendar_today_outlined,
                ),
                _field(
                  CourseEventField.time,
                  context.tr("Start time"),
                  hint: 'HH:mm',
                  icon: Icons.schedule,
                ),
                _field(
                  CourseEventField.duration,
                  context.tr("Duration (minutes)"),
                  hint: widget.study ? '25' : '90',
                ),
                if (widget.study)
                  Text(
                    context.tr(
                      "Choose 1–180 minutes. Open the focus timer from the saved session when you’re ready to start.",
                    ),
                  )
                else
                  _field(
                    CourseEventField.location,
                    context.tr("Location"),
                    hint: context.tr("Hall A"),
                  ),
                if (widget.suggestion != null)
                  if (_draft.preview case final span?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        context.tr(
                          "Add one study session\n{0}\nExisting events stay in place.",
                          [scheduleSpan(span.start, span.end, widget.zone)],
                        ),
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                if (_message != null)
                  AppErrorBanner(key: _banner, message: _message!),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      child: Text(context.tr("Cancel")),
                    ),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(
                        _busy
                            ? context.tr("Please wait…")
                            : _uncertain
                            ? context.tr("Check saved {0}", [context.tr(_name)])
                            : context.tr("Save {0}", [context.tr(_name)]),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
