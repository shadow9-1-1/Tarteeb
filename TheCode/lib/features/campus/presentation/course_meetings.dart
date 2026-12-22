import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../domain/course_detail.dart';
import '../domain/meeting_form.dart';
import 'meeting_dialog.dart';

class CourseMeetings extends StatelessWidget {
  const CourseMeetings({required this.detail, super.key});
  final CourseDetail detail;

  @override
  Widget build(BuildContext context) {
    void open({MeetingDocument? meeting, bool archive = false}) {
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => MeetingDialog(
          course: detail.course,
          zone: meeting?.timeZone ?? detail.timeZone,
          now: detail.now,
          meeting: meeting,
          archive: archive,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (detail.meetings.isEmpty)
          Text(
            context.tr(
              "No weekly meetings yet. Add a lecture, lab or tutorial for this course.",
            ),
          ),
        for (final m in detail.meetings)
          Card(
            key: ValueKey('course-meeting-${m.metadata.id}'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    '${context.tr(meetingDays[m.weekday - 1])} · ${meetingTime(m.startMinute)}–${meetingTime(m.endMinute)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    [
                      if (m.title !=
                          '${detail.course.code} · ${m.meetingKind.label}')
                        m.title,
                      context.tr(m.meetingKind.label),
                      if (m.room.isNotEmpty) m.room,
                    ].join(' · '),
                  ),
                  Text(
                    context.tr("{0} to {1} · {2}", [
                      context.displayDate(m.validFrom),
                      context.displayDate(m.validUntil),
                      m.timeZone,
                    ]),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: () => open(meeting: m),
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(context.tr("Edit meeting")),
                      ),
                      TextButton.icon(
                        onPressed: () => open(meeting: m, archive: true),
                        icon: const Icon(Icons.archive_outlined),
                        label: Text(context.tr("Archive meeting")),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            onPressed: () => open(),
            icon: const Icon(Icons.add),
            label: Text(context.tr("Add meeting")),
          ),
        ),
      ],
    );
  }
}
