import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_text_field.dart';
import '../application/schedule_import_view_model.dart';
import '../domain/meeting_form.dart';
import '../domain/university_schedule.dart';

class ScheduleImportDialog extends ConsumerStatefulWidget {
  const ScheduleImportDialog({super.key});
  @override
  ConsumerState<ScheduleImportDialog> createState() =>
      _ScheduleImportDialogState();
}

class _ScheduleImportDialogState extends ConsumerState<ScheduleImportDialog> {
  final _form = GlobalKey<FormState>();
  final _term = TextEditingController();
  bool _linkError = false;

  @override
  void dispose() {
    _term.dispose();
    super.dispose();
  }

  Future<void> _openPortal() async {
    try {
      if (await launchUrl(
        Uri.parse(universitySchedulePage),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Keep the file chooser usable if a browser isn't available.
    }
    if (mounted) setState(() => _linkError = true);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(scheduleImportProvider);
    final model = ref.read(scheduleImportProvider.notifier);
    final schedule = state.schedule;
    final theme = Theme.of(context);
    final problem = switch (state.problem) {
      ScheduleProblem.empty => 'No weekly classes found.',
      ScheduleProblem.size => 'Choose a calendar of 512 KiB or less.',
      ScheduleProblem.unsupported => 'Choose a valid Zewail City SS-to-ical weekly schedule. Check the file format, dates and class types.',
      ScheduleProblem.limit =>
        'Choose a single term with up to 12 courses and 80 weekly classes.',
      ScheduleProblem.picker =>
        'Could not read the calendar. Choose the file again.',
      ScheduleProblem.save => 'Import not confirmed. Check your connection and retry. Existing classes will be kept.',
      ScheduleProblem.conflict => 'An imported course or class is archived or unavailable. Check your courses before importing.',
      ScheduleProblem.access => 'Your session changed. Sign in again.',
      null => null,
    };
    return PopScope(
      canPop: !state.busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          context.tr(switch (state.step) {
            ImportStep.done => 'Import complete',
            ImportStep.review || ImportStep.saving => 'Review schedule',
            _ => 'Import schedule',
          }),
        ),
        content: SizedBox(
          width: 460,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Text(
                'Zewail City · PowerCampus',
                style: theme.textTheme.titleMedium,
              ),
              if (problem != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    context.tr(problem),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              if (state.step == ImportStep.done) ...[
                Text(
                  state.added == 0
                      ? context.tr('These classes are already saved.')
                      : context.tr('Weekly classes added: {0}', [state.added]),
                ),
                if (state.added > 0 && state.added < schedule!.meetings.length)
                  Text(
                    context.tr('Existing classes kept: {0}', [
                      schedule.meetings.length - state.added,
                    ]),
                  ),
              ] else if (schedule == null) ...[
                Text(
                  context.tr(
                    'Select calendar.ics from your own SS-to-ical export. Review the classes before saving them to your timetable.',
                  ),
                ),
                TextButton.icon(
                  onPressed: state.busy ? null : _openPortal,
                  icon: const Icon(Icons.open_in_new),
                  label: Text(context.tr('Open Self-Service')),
                ),
                if (_linkError) SelectableText(universitySchedulePage),
                Form(
                  key: _form,
                  child: AppTextField(
                    label: context.tr('Academic term'),
                    controller: _term,
                    enabled: !state.busy,
                    hintText: context.tr('Example: Spring 2027'),
                    validator: (v) =>
                        v == null || v.trim().isEmpty || v.trim().length > 80
                        ? 'Enter a term of 1 to 80 characters.'
                        : null,
                  ),
                ),
                Text(
                  context.tr(
                    'Use the same term name when importing again. Times are in Cairo local time.',
                  ),
                  style: theme.textTheme.bodySmall,
                ),
              ] else ...[
                Text(
                  context.tr('{0} courses · {1} weekly classes', [
                    schedule.courses.length,
                    schedule.meetings.length,
                  ]),
                ),
                Text(
                  context.tr(
                    'Cairo local time. Existing classes are kept. No classes will be removed.',
                  ),
                ),
                for (final course in schedule.courses) ...[
                  const Divider(height: 1),
                  Text(
                    '${course.code} · ${course.title}',
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(course.term, style: theme.textTheme.labelLarge),
                  for (final m in schedule.meetings.where(
                    (m) => m.courseId == course.metadata.id,
                  ))
                    Text(
                      [
                        '${context.tr(meetingDays[m.weekday - 1])} · ${context.tr(m.meetingKind.label)}',
                        '${meetingTime(m.startMinute)}–${meetingTime(m.endMinute)}',
                        '${context.displayDate(m.validFrom)} – ${context.displayDate(m.validUntil)}',
                        if (m.room.isNotEmpty) m.room,
                      ].join('\n'),
                    ),
                ],
              ],
              if (state.busy)
                LinearProgressIndicator(
                  semanticsLabel: context.tr(
                    state.step == ImportStep.reading
                        ? 'Reading schedule'
                        : 'Importing schedule',
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: state.busy ? null : () => Navigator.pop(context),
            child: Text(
              context.tr(state.step == ImportStep.done ? 'Close' : 'Cancel'),
            ),
          ),
          if (state.step == ImportStep.select)
            FilledButton(
              onPressed: () {
                if (_form.currentState!.validate()) {
                  FocusScope.of(context).unfocus();
                  model.choose(_term.text);
                }
              },
              child: Text(context.tr('Choose .ics file')),
            ),
          if (state.step == ImportStep.review) ...[
            TextButton(
              onPressed: model.reset,
              child: Text(context.tr('Change file')),
            ),
            FilledButton(
              onPressed: model.save,
              child: Text(context.tr('Confirm import')),
            ),
          ],
          if (state.step == ImportStep.done)
            FilledButton(
              onPressed: () => Navigator.pop(context, schedule!.firstClass),
              child: Text(context.tr('View first week')),
            ),
        ],
      ),
    );
  }
}
