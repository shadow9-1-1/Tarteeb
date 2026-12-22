import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/state/repository_async.dart';
import '../../../core/domain/repository_failure.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/repository_error.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/course_providers.dart';
import '../domain/course_form.dart';

/// Embedded only in the live Campus workspace. The demo remains read-only.
class CourseManagement extends ConsumerWidget {
  const CourseManagement({this.courseId, super.key});
  final String? courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> open(CourseDocument? course, {bool archive = false}) async {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CourseDialog(course: course, archive: archive),
      );
      if (context.mounted && course != null) {
        ref.invalidate(courses.item((TaskMode.campus, course.metadata.id)));
      }
    }

    if (courseId == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.icon(
          onPressed: () => open(null),
          icon: const Icon(Icons.add),
          label: Text(context.tr("Add course")),
        ),
      );
    }
    final provider = courses.item((TaskMode.campus, courseId!));
    return RepositoryStateView(
      state: ref.watch(provider),
      loadingLabel: context.tr("Loading course controls"),
      errorMessage: context.tr("Course could not be loaded."),
      onRetry: () => ref.invalidate(provider),
      builder: (course) => course == null
          ? const SizedBox.shrink()
          : course.archived
          ? Text(
              context.tr(
                "Course archived. Linked records have been preserved.",
              ),
            )
          : Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => open(course),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(context.tr("Edit course")),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    ref.invalidate(courseLinksProvider(course.metadata.id));
                    open(course, archive: true);
                  },
                  icon: const Icon(Icons.archive_outlined),
                  label: Text(context.tr("Archive course")),
                ),
              ],
            ),
    );
  }
}

class CourseDialog extends ConsumerStatefulWidget {
  const CourseDialog({this.course, this.archive = false, super.key});
  final CourseDocument? course;
  final bool archive;
  @override
  ConsumerState<CourseDialog> createState() => _CourseDialogState();
}

class _CourseDialogState extends ConsumerState<CourseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final Map<CourseField, TextEditingController> _inputs;
  DocumentMetadata? _metadata;
  String? _ownerId;
  CourseDocument? _submitted;
  Object? _error;
  bool _busy = false, _uncertain = false;

  @override
  void initState() {
    super.initState();
    final course = widget.course;
    _metadata = course?.metadata;
    _ownerId = course?.metadata.ownerId;
    _inputs = {
      for (final field in CourseField.values)
        field: TextEditingController(
          text: switch (field) {
            CourseField.code => course?.code ?? '',
            CourseField.title => course?.title ?? '',
            CourseField.term => course?.term ?? '',
            CourseField.instructor => course?.instructor ?? '',
            CourseField.color => course?.color ?? '#6750A4',
            CourseField.credits => course?.credits?.toString() ?? '',
          },
        ),
    };
  }

  @override
  void dispose() {
    for (final input in _inputs.values) {
      input.dispose();
    }
    super.dispose();
  }

  CourseForm get _input => CourseForm({
    for (final entry in _inputs.entries) entry.key: entry.value.text,
  });

  Future<void> _save() async {
    if (_busy || _uncertain) return;
    if (!widget.archive && !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = ref.read(courses.repository);
      if (_ownerId != repository.ownerId) return;
      _metadata ??= repository.newMetadata();
      if (_metadata!.ownerId != repository.ownerId) return;
      _submitted = widget.archive
          ? archiveCourse(widget.course!)
          : _input.document(
              _metadata!,
              room: widget.course?.room ?? '',
              grade: widget.course?.grade,
            );
      final mutation = ref.read(courses.mutations(TaskMode.campus).notifier);
      final receipt = widget.course == null
          ? await mutation.create(_submitted!)
          : await mutation.update(_submitted!);
      if (!mounted) return;
      if (receipt != null) {
        Navigator.of(context).pop();
        return;
      }
      _error = ref.read(courses.mutations(TaskMode.campus)).error;
      _uncertain =
          _error != null && repositoryFailure(_error!).writeMayHaveCommitted;
    } catch (error) {
      _error = error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkSaved() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = ref.read(courses.repository);
      final saved = await repository.fetch(_metadata!.id, TaskMode.campus);
      if (!mounted || !identical(ref.read(courses.repository), repository)) {
        return;
      }
      if (saved != null && mapEquals(saved.fields, _submitted!.fields)) {
        ref.invalidate(courses.list(TaskMode.campus));
        ref.invalidate(courses.item((TaskMode.campus, saved.metadata.id)));
        ref.read(planningRevisionProvider(TaskMode.campus).notifier).changed();
        Navigator.of(context).pop();
      } else if (saved == null && widget.course == null) {
        setState(() => _uncertain = false);
      } else {
        // A different saved version must be reopened before another write.
        setState(() => _error = const RepositoryFailure(FailureKind.conflict));
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the acknowledged mutation alive and observe session replacement.
    ref.watch(courses.mutations(TaskMode.campus));
    final ModeRepository<CourseDocument> repository;
    try {
      repository = ref.watch(courses.repository);
    } catch (_) {
      return AlertDialog(
        title: Text(context.tr("Session ended")),
        content: Text(context.tr("Sign in again to manage your courses.")),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr("Close")),
          ),
        ],
      );
    }
    _ownerId ??= repository.ownerId;
    final sameOwner = repository.ownerId == _ownerId;
    final links = widget.archive && sameOwner
        ? ref.watch(courseLinksProvider(widget.course!.metadata.id))
        : null;
    final title = widget.archive
        ? context.tr("Archive course?")
        : widget.course == null
        ? context.tr("Add course")
        : context.tr("Edit course");
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(12),
        title: Text(title),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!sameOwner)
                  Text(
                    context.tr(
                      "Your account changed. Close this form and reopen it.",
                    ),
                  )
                else if (widget.archive) ...[
                  Text(
                    context.tr("Archive {0} — {1}?", [
                      widget.course!.code,
                      widget.course!.title,
                    ]),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.tr(
                      "This hides the course from active course lists. Linked assignments, meetings, calendar events and study records will be kept with their existing course links. Nothing is deleted.",
                    ),
                  ),
                  const SizedBox(height: 12),
                  RepositoryStateView(
                    state: links!,
                    loadingLabel: context.tr("Checking linked records"),
                    errorMessage: context.tr(
                      "Linked records could not be checked.",
                    ),
                    onRetry: () => ref.invalidate(
                      courseLinksProvider(widget.course!.metadata.id),
                    ),
                    builder: (records) => Text(
                      context.tr(
                        "{0} active records link directly to this course: {1} assignments/tasks, {2} meetings, {3} focus sessions, {4} calendar events. Already archived and indirectly linked records are also preserved.",
                        [
                          records.length,
                          records.whereType<TaskDocument>().length,
                          records.whereType<MeetingDocument>().length,
                          records.whereType<FocusDocument>().length,
                          records.whereType<CalendarDocument>().length,
                        ],
                      ),
                    ),
                  ),
                ] else
                  Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        for (final field in CourseField.values)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: TextFormField(
                              key: ValueKey('course-${field.name}'),
                              controller: _inputs[field],
                              enabled: !_busy && !_uncertain,
                              decoration: InputDecoration(
                                labelText: switch (field) {
                                  CourseField.code => context.tr("Course code"),
                                  CourseField.title => context.tr("Title"),
                                  CourseField.term => context.tr("Term"),
                                  CourseField.instructor => context.tr(
                                    "Instructor",
                                  ),
                                  CourseField.color => context.tr(
                                    "Color (#RRGGBB)",
                                  ),
                                  CourseField.credits => context.tr(
                                    "Credits (optional)",
                                  ),
                                },
                              ),
                              keyboardType: field == CourseField.credits
                                  ? const TextInputType.numberWithOptions(
                                      decimal: true,
                                    )
                                  : TextInputType.text,
                              validator: (_) =>
                                  context.validation(_input.error(field)),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (_error != null)
                  AppErrorBanner(
                    message: repositoryWriteMessage(
                      _error!,
                      context.tr(
                        "Could not confirm these changes. Close and reopen the course to check its saved version.",
                      ),
                    ),
                  ),
                if (_uncertain)
                  TextButton(
                    onPressed: _busy || !sameOwner ? null : _checkSaved,
                    child: Text(context.tr("Check saved course")),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(context.tr("Cancel")),
          ),
          FilledButton(
            onPressed:
                _busy ||
                    _uncertain ||
                    !sameOwner ||
                    (widget.archive && links?.asData == null)
                ? null
                : _save,
            child: Text(
              _busy
                  ? context.tr("Saving…")
                  : widget.archive
                  ? context.tr("Archive")
                  : context.tr("Save course"),
            ),
          ),
        ],
      ),
    );
  }
}
