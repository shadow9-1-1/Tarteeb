import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task_deadline.dart';
import '../application/timetable_providers.dart';
import '../domain/meeting_form.dart';
import '../domain/study_slots.dart';
import 'course_event_dialog.dart';

class StudySlotsScreen extends ConsumerStatefulWidget {
  const StudySlotsScreen({this.courseId, super.key});
  final String? courseId;

  @override
  ConsumerState<StudySlotsScreen> createState() => _StudySlotsScreenState();
}

class _StudySlotsScreenState extends ConsumerState<StudySlotsScreen> {
  late final AppLifecycleListener _lifecycle;
  late String? _courseId = widget.courseId;
  String _from = const StudyWindow().from;
  String _until = const StudyWindow().until;
  String _minutes = const StudyWindow().minutes;
  int _limit = 7;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _refresh() => ref.invalidate(timetableRecordsProvider);

  Future<void> _review(
    CourseDocument course,
    StudySlot slot,
    String zone,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CourseEventDialog(
        course: course,
        zone: zone,
        now: ref.read(appClockProvider)(),
        study: true,
        suggestion: slot,
      ),
    );
    if (mounted && saved == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr("Study session saved."))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(liveDashboardEnabledProvider)) {
      return sectionBox(
        Text(context.tr("Sign in to find study time in your Campus schedule.")),
      );
    }
    final now =
        ref.watch(appNowProvider).asData?.value ?? ref.read(appClockProvider)();
    return sectionBox(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () => context.go('/campus'),
                icon: const Icon(Icons.arrow_back),
                label: Text(context.tr("Campus dashboard")),
              ),
              TextButton(
                onPressed: () => context.go('/campus/classes'),
                child: Text(context.tr("Weekly timetable")),
              ),
              IconButton(
                tooltip: context.tr("Refresh study slots"),
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          Semantics(
            header: true,
            child: Text(
              context.tr("Free study slots"),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          RepositoryStateView(
            state: ref.watch(timetableRecordsProvider),
            loadingLabel: context.tr("Checking your Campus schedule"),
            errorMessage: context.tr(
              "Could not check your schedule. Please try again.",
            ),
            onRetry: _refresh,
            builder: (records) => _results(records, now),
          ),
        ],
      ),
    );
  }

  Widget _results(PlanningRecords records, DateTime now) {
    final courses = records.courses.where((c) => !c.archived).toList();
    final selected = _courseId == null && courses.length == 1
        ? courses.single
        : courses.where((c) => c.metadata.id == _courseId).firstOrNull;
    final window = StudyWindow(from: _from, until: _until, minutes: _minutes);
    final error = window.error;
    final slots = error == null
        ? window.suggest(records, now)
        : const <StudySlot>[];
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Text(
          context.tr("Next 7 days · {0}", [records.timeZone]),
          style: theme.textTheme.titleMedium,
        ),
        Text(
          context.tr(
            "See the earliest fit in each gap between Campus classes and scheduled activities.",
          ),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _field(context.tr("From"), _from, (v) => _from = v),
            _field(context.tr("Until"), _until, (v) => _until = v),
            _field(
              context.tr("Minutes"),
              _minutes,
              (v) => _minutes = v,
              number: true,
            ),
          ],
        ),
        if (courses.isEmpty) ...[
          Text(context.tr("Add a course to schedule a study session.")),
          OutlinedButton(
            onPressed: () => context.go('/campus/courses'),
            child: Text(context.tr("Courses")),
          ),
        ] else
          DropdownButtonFormField<String>(
            key: ValueKey((records.ownerId, selected?.metadata.id)),
            initialValue: selected?.metadata.id,
            isExpanded: true,
            style: theme.textTheme.bodyMedium,
            itemHeight: null,
            decoration: InputDecoration(
              labelText: context.tr("Course"),
              helperText: selected == null
                  ? context.tr("Choose a course to review a slot.")
                  : null,
              errorText: selected == null && _courseId != null
                  ? context.tr("Course unavailable. Choose another course.")
                  : null,
              errorMaxLines: 3,
            ),
            items: [
              for (final course in courses)
                DropdownMenuItem(
                  value: course.metadata.id,
                  child: Text(
                    '${course.code} · ${course.term} · ${course.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) => setState(() => _courseId = value),
          ),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          )
        else if (slots.isEmpty)
          Text(
            context.tr(
              "No free slots in the next 7 days. Try a shorter session or wider daily hours.",
            ),
          )
        else ...[
          for (final slot in slots.take(_limit))
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${context.tr(meetingDays[slot.start.weekday - 1])} · ${context.displayDate(TaskDeadline.dateKey(slot.start))}',
                        ),
                        Text(
                          '${meetingTime(slot.minute)} – ${meetingTime(slot.minute + slot.duration.inMinutes)}',
                          style: theme.textTheme.titleLarge,
                        ),
                      ],
                    ),
                    if (selected != null)
                      FilledButton.tonal(
                        onPressed: () =>
                            _review(selected, slot, records.timeZone),
                        child: Text(context.tr("Review slot")),
                      ),
                  ],
                ),
              ),
            ),
          if (slots.length > _limit)
            TextButton(
              onPressed: () => setState(() => _limit += 7),
              child: Text(context.tr("Show more slots")),
            ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _field(
    String label,
    String initial,
    ValueChanged<String> change, {
    bool number = false,
  }) => SizedBox(
    width: 100,
    child: TextFormField(
      key: ValueKey('slot-$label'),
      initialValue: initial,
      keyboardType: number ? TextInputType.number : TextInputType.datetime,
      decoration: InputDecoration(
        labelText: label,
        hintText: number ? '1–180' : 'HH:mm',
      ),
      onChanged: (value) => setState(() {
        change(value);
        _limit = 7;
      }),
    ),
  );
}
