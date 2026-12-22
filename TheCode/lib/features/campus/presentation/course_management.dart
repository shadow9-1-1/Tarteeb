import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
          label: const Text('Add course'),
        ),
      );
    }
    final provider = courses.item((TaskMode.campus, courseId!));
    return RepositoryStateView(
      state: ref.watch(provider),
      loadingLabel: 'Loading course controls',
      errorMessage: 'Course could not be loaded.',
      onRetry: () => ref.invalidate(provider),
      builder: (course) => course == null
          ? const SizedBox.shrink()
          : course.archived
          ? const Text('Course archived. Linked records have been preserved.')
          : Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => open(course),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit course'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    ref.invalidate(courseLinksProvider(course.metadata.id));
                    open(course, archive: true);
                  },
                  icon: const Icon(Icons.archive_outlined),
                  label: const Text('Archive course'),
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
        title: const Text('Session ended'),
        content: const Text('Sign in again to manage your courses.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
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
        ? 'Archive course?'
        : widget.course == null
        ? 'Add course'
        : 'Edit course';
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
                  const Text(
                    'Your account changed. Close this form and reopen it.',
                  )
                else if (widget.archive) ...[
                  Text(
                    'Archive ${widget.course!.code} — ${widget.course!.title}?',
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'This hides the course from active course lists. Linked assignments, meetings, calendar events and study records will be kept with their existing course links. Nothing is deleted.',
                  ),
                  const SizedBox(height: 12),
                  RepositoryStateView(
                    state: links!,
                    loadingLabel: 'Checking linked records',
                    errorMessage: 'Linked records could not be checked.',
                    onRetry: () => ref.invalidate(
                      courseLinksProvider(widget.course!.metadata.id),
                    ),
                    builder: (records) => Text(
                      '${records.length} active records link directly to this course: '
                      '${records.whereType<TaskDocument>().length} assignments/tasks, '
                      '${records.whereType<MeetingDocument>().length} meetings, '
                      '${records.whereType<FocusDocument>().length} focus sessions, '
                      '${records.whereType<CalendarDocument>().length} calendar events. '
                      'Already archived and indirectly linked records are also preserved.',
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
                                  CourseField.code => 'Course code',
                                  CourseField.title => 'Title',
                                  CourseField.term => 'Term',
                                  CourseField.instructor => 'Instructor',
                                  CourseField.color => 'Color (#RRGGBB)',
                                  CourseField.credits => 'Credits (optional)',
                                },
                              ),
                              keyboardType: field == CourseField.credits
                                  ? const TextInputType.numberWithOptions(
                                      decimal: true,
                                    )
                                  : TextInputType.text,
                              validator: (_) => _input.error(field),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (_error != null)
                  AppErrorBanner(
                    message: repositoryWriteMessage(
                      _error!,
                      'Could not confirm these changes. Close and reopen the course to check its saved version.',
                    ),
                  ),
                if (_uncertain)
                  TextButton(
                    onPressed: _busy || !sameOwner ? null : _checkSaved,
                    child: const Text('Check saved course'),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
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
                  ? 'Saving…'
                  : widget.archive
                  ? 'Archive'
                  : 'Save course',
            ),
          ),
        ],
      ),
    );
  }
}
