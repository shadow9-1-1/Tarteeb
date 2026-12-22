import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/domain/field_validation.dart';
import '../../../core/state/repository_async.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/dashboard/domain/dashboard.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/meeting_form.dart';
import 'schedule_warnings.dart';

class MeetingDialog extends ConsumerStatefulWidget {
  const MeetingDialog({
    required this.course,
    required this.zone,
    required this.now,
    this.meeting,
    this.archive = false,
    super.key,
  });

  final CourseDocument course;
  final String zone;
  final DateTime now;
  final MeetingDocument? meeting;
  final bool archive;

  @override
  ConsumerState<MeetingDialog> createState() => _MeetingDialogState();
}

class _MeetingDialogState extends ConsumerState<MeetingDialog> {
  static const _mode = TaskMode.campus;
  final _keys = {for (final f in MeetingField.values) f: GlobalKey()};
  final _banner = GlobalKey();
  late final ModeRepository<MeetingDocument> _repository;
  late final Map<MeetingField, TextEditingController> _inputs;
  late final DateTime _today;
  late MeetingKind _kind;
  late int _day;
  Map<MeetingField, String> _errors = {};
  String? _error;
  MeetingDocument? _submitted;
  bool _busy = false, _uncertain = false;
  bool get _enabled => !_busy && !_uncertain;

  @override
  void initState() {
    super.initState();
    _repository = ref.read(meetings.repository);
    final m = widget.meeting;
    final local = DashboardCalculator.local(widget.now, widget.zone);
    _today = DateTime(local.year, local.month, local.day);
    _kind = m?.meetingKind ?? MeetingKind.lecture;
    _day = m?.weekday ?? local.weekday;
    final initial = {
      MeetingField.start: m == null ? '' : meetingTime(m.startMinute),
      MeetingField.end: m == null ? '' : meetingTime(m.endMinute),
      MeetingField.from: m?.validFrom ?? DashboardCalculator.dateKey(local),
      MeetingField.until: m?.validUntil ?? '',
      MeetingField.room: m?.room ?? widget.course.room,
      MeetingField.title:
          m == null || m.title == '${widget.course.code} · ${_kind.label}'
          ? ''
          : m.title,
    };
    _inputs = {
      for (final e in initial.entries)
        e.key: TextEditingController(text: e.value),
    };
  }

  @override
  void dispose() {
    for (final input in _inputs.values) {
      input.dispose();
    }
    super.dispose();
  }

  MeetingForm get _draft => MeetingForm(
    kind: _kind,
    weekday: _day,
    start: _inputs[MeetingField.start]!.text,
    end: _inputs[MeetingField.end]!.text,
    from: _inputs[MeetingField.from]!.text,
    until: _inputs[MeetingField.until]!.text,
    room: _inputs[MeetingField.room]!.text,
    title: _inputs[MeetingField.title]!.text,
  );

  void _reveal(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = key.currentContext;
      if (target != null) Scrollable.ensureVisible(target, alignment: 0.4);
    });
  }

  Future<void> _save() async {
    if (!_enabled || !identical(_repository, ref.read(meetings.repository))) {
      return;
    }
    final draft = _draft;
    final original = widget.meeting;
    if (!widget.archive) {
      setState(() => _errors = draft.errors);
      if (_errors.isNotEmpty) {
        _reveal(_keys[_errors.keys.first]!);
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final metadata =
          original?.metadata ??
          _submitted?.metadata ??
          _repository.newMetadata();
      _submitted = widget.archive
          ? PlanningDocument.fromFields(metadata, DocumentKind.meeting, {
              ...original!.fields,
              'archived': true,
            }) as MeetingDocument
          : draft.document(metadata, widget.course, widget.zone);
      if (!widget.archive) {
        final confirmed = await confirmCampusSchedule(
          context,
          ref,
          (schedule) => schedule.forMeeting(_submitted!),
        );
        if (!mounted ||
            !confirmed ||
            !identical(_repository, ref.read(meetings.repository))) {
          return;
        }
      }
      final mutation = ref.read(meetings.mutations(_mode).notifier);
      final receipt = original == null
          ? await mutation.create(_submitted!)
          : await mutation.update(_submitted!);
      if (!mounted) return;
      if (receipt != null) {
        Navigator.of(context).pop();
        return;
      }
      throw ref.read(meetings.mutations(_mode)).error ??
          StateError(context.tr("Session changed"));
    } catch (error) {
      if (!mounted) return;
      _uncertain = repositoryFailure(error).writeMayHaveCommitted;
      _error = repositoryWriteMessage(
        error,
        context.tr("Could not save the meeting. Please try again."),
      );
      _reveal(_banner);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkSaved() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final id = _submitted!.metadata.id;
      final saved = await _repository.fetch(id, _mode);
      if (!mounted || !identical(_repository, ref.read(meetings.repository))) {
        return;
      }
      if (saved != null && mapEquals(saved.fields, _submitted!.fields)) {
        ref.invalidate(meetings.list(_mode));
        ref.invalidate(meetings.item((_mode, id)));
        ref.read(planningRevisionProvider(_mode).notifier).changed();
        Navigator.of(context).pop();
      } else if (widget.meeting == null
          ? saved == null
          : saved != null &&
                mapEquals(saved.fields, widget.meeting!.fields) &&
                saved.metadata.updatedAt ==
                    widget.meeting!.metadata.updatedAt) {
        _uncertain = false;
        _error = context.tr("Changes were not saved. You can try again.");
      } else {
        _error = context.tr(
          "The saved meeting changed. Close this form and refresh the course.",
        );
      }
    } catch (error) {
      _error = repositoryReadMessage(
        error,
        context.tr("Could not check the meeting. Try again."),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(MeetingField field, bool date) async {
    final input = _inputs[field]!;
    final value = input.text.trim();
    if (date) {
      final selected = await showDatePicker(
        context: context,
        initialDate: validateDate(value, required: true) == null
            ? DateTime.parse(value)
            : _today,
        firstDate: DateTime(1),
        lastDate: DateTime(9999, 12, 31),
      );
      if (!mounted || selected == null) return;
      input.text = DashboardCalculator.dateKey(selected);
    } else {
      final selected = await showTimePicker(
        context: context,
        initialTime: validateTime(value, required: true) == null
            ? TimeOfDay(
                hour: int.parse(value.substring(0, 2)),
                minute: int.parse(value.substring(3)),
              )
            : TimeOfDay(hour: field == MeetingField.start ? 9 : 10, minute: 0),
      );
      if (!mounted || selected == null) return;
      input.text = meetingTime(selected.hour * 60 + selected.minute);
    }
    _validateChanges();
  }

  void _validateChanges() {
    if (_errors.isNotEmpty) setState(() => _errors = _draft.errors);
  }

  Widget _input(MeetingField field, String label) {
    final date = field == MeetingField.from || field == MeetingField.until;
    final time = field == MeetingField.start || field == MeetingField.end;
    return KeyedSubtree(
      key: _keys[field],
      child: TextField(
        key: ValueKey('meeting-${field.name}'),
        controller: _inputs[field],
        enabled: _enabled,
        onChanged: (_) => _validateChanges(),
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: label,
          hintText: date
              ? 'YYYY-MM-DD'
              : time
              ? 'HH:mm'
              : null,
          errorText: context.validation(_errors[field]),
          errorMaxLines: 8,
          suffixIcon: date || time
              ? IconButton(
                  tooltip: context.tr("Choose {0}", [
                    context.tr(label.toLowerCase()),
                  ]),
                  onPressed: _enabled ? () => _pick(field, date) : null,
                  icon: Icon(
                    date ? Icons.calendar_today_outlined : Icons.schedule,
                  ),
                )
              : null,
        ),
      ),
    );
  }

  Widget _pair(Widget first, Widget second) => LayoutBuilder(
    builder: (context, constraints) =>
        constraints.maxWidth >= 360 &&
            MediaQuery.textScalerOf(context).scale(16) <= 18
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(child: first),
              Expanded(child: second),
            ],
          )
        : Column(spacing: 16, children: [first, second]),
  );

  @override
  Widget build(BuildContext context) {
    ref.watch(meetings.mutations(_mode));
    final m = widget.meeting;
    ModeRepository<MeetingDocument>? current;
    try {
      current = ref.watch(meetings.repository);
    } catch (_) {
      // The account may have signed out while the dialog was open.
    }
    if (!identical(current, _repository) ||
        _repository.ownerId != widget.course.metadata.ownerId) {
      return AlertDialog(
        title: Text(context.tr("Session changed")),
        content: Text(context.tr("Close this form and reopen the course.")),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr("Close")),
          ),
        ],
      );
    }
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 520,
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
                    widget.archive
                        ? context.tr("Archive meeting?")
                        : m == null
                        ? context.tr("Add meeting")
                        : context.tr("Edit meeting"),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                if (widget.archive)
                  Text(
                    context.tr(
                      "Remove {0} on {1} at {2} from the active schedule? This archives the entire weekly series.",
                      [
                        m!.title,
                        context.tr(meetingDays[m.weekday - 1]),
                        meetingTime(m.startMinute),
                      ],
                    ),
                  )
                else ...[
                  Text(
                    '${widget.course.code} · ${widget.course.term} · ${widget.zone}',
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final kind in MeetingKind.values)
                        ChoiceChip(
                          label: Text(context.tr(kind.label)),
                          selected: _kind == kind,
                          onSelected: _enabled
                              ? (_) => setState(() => _kind = kind)
                              : null,
                        ),
                    ],
                  ),
                  Text(
                    context.tr("Repeats every week"),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final (index, day) in meetingDays.indexed)
                        ChoiceChip(
                          tooltip: context.tr(day),
                          label: Text(context.tr(day.substring(0, 3))),
                          showCheckmark: false,
                          selected: _day == index + 1,
                          onSelected: _enabled
                              ? (_) {
                                  setState(() => _day = index + 1);
                                  _validateChanges();
                                }
                              : null,
                        ),
                    ],
                  ),
                  _pair(
                    _input(MeetingField.start, context.tr("Start time")),
                    _input(MeetingField.end, context.tr("End time")),
                  ),
                  _pair(
                    _input(MeetingField.from, context.tr("Start date")),
                    _input(MeetingField.until, context.tr("End date")),
                  ),
                  _input(MeetingField.room, context.tr("Room (optional)")),
                  _input(MeetingField.title, context.tr("Title (optional)")),
                ],
                if (_error != null)
                  AppErrorBanner(key: _banner, message: _error!),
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
                      onPressed: _busy
                          ? null
                          : _uncertain
                          ? _checkSaved
                          : _save,
                      child: Text(
                        _busy
                            ? context.tr("Please wait…")
                            : _uncertain
                            ? context.tr("Check saved meeting")
                            : widget.archive
                            ? context.tr("Archive")
                            : context.tr("Save meeting"),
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
