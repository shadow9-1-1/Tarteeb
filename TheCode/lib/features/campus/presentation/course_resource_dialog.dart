import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/repository_error.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/course_resource_providers.dart';

class CourseResourceDialog extends ConsumerStatefulWidget {
  const CourseResourceDialog({
    required this.course,
    this.item,
    this.archive = false,
    super.key,
  }) : assert(!archive || item != null);
  final CourseDocument course;
  final CourseResourceDocument? item;
  final bool archive;

  @override
  ConsumerState<CourseResourceDialog> createState() =>
      _CourseResourceDialogState();
}

class _CourseResourceDialogState extends ConsumerState<CourseResourceDialog> {
  late final ModeRepository<CourseResourceDocument> _repository;
  late final TextEditingController _link, _notes;
  final _banner = GlobalKey();
  DocumentMetadata? _metadata;
  bool _busy = false, _reload = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository = ref.read(courseResources.repository);
    _link = TextEditingController(text: widget.item?.url);
    _notes = TextEditingController(text: widget.item?.notes);
    _metadata = widget.item?.metadata;
  }

  @override
  void dispose() {
    _link.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _showError(String message) {
    setState(() => _error = message);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _banner.currentContext;
      if (target != null) Scrollable.ensureVisible(target, alignment: 1);
    });
  }

  Future<void> _submit() async {
    if (_busy ||
        _reload ||
        !identical(_repository, ref.read(courseResources.repository))) {
      return;
    }
    FocusScope.of(context).unfocus();
    final link = _link.text.trim();
    final notes = _notes.text.trim();
    if (link.isEmpty && notes.isEmpty) {
      _showError(context.tr("Enter a URL, a note or both."));
      return;
    }
    if (link.isNotEmpty && !validCourseUrl(link)) {
      _showError(
        context.tr(
          "Enter a valid http:// or https:// URL of up to 2,048 characters.",
        ),
      );
      return;
    }
    if (notes.length > 10000) {
      _showError(context.tr("Use up to 10,000 characters for the note."));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _metadata ??= _repository.newMetadata();
      final document = CourseResourceDocument(
        metadata: _metadata!,
        courseId: widget.course.metadata.id,
        url: link.isEmpty ? null : link,
        notes: notes,
        archived: widget.archive,
      );
      final provider = courseResources.mutations(TaskMode.campus);
      final mutation = ref.read(provider.notifier);
      final ack = widget.item == null
          ? await mutation.create(document)
          : await mutation.update(document);
      if (!mounted ||
          !identical(_repository, ref.read(courseResources.repository))) {
        return;
      }
      if (ack == null) {
        throw ref.read(provider).error ??
            StateError(context.tr("Save unavailable"));
      }
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      final failure = repositoryFailure(error);
      _reload =
          failure.writeMayHaveCommitted ||
          failure.kind == FailureKind.conflict ||
          failure.kind == FailureKind.notFound;
      _showError(
        repositoryWriteMessage(
          error,
          context.tr("Could not save this resource. Try again."),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(courseResources.mutations(TaskMode.campus));
    final course = widget.course;
    final item = widget.item;
    bool current;
    try {
      current =
          identical(_repository, ref.watch(courseResources.repository)) &&
          _repository.ownerId == course.metadata.ownerId &&
          !course.archived &&
          (item == null ||
              item.metadata.ownerId == _repository.ownerId &&
                  item.courseId == course.metadata.id &&
                  !item.archived);
    } catch (_) {
      current = false;
    }
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        insetPadding: const EdgeInsets.all(16),
        scrollable: true,
        title: Text(
          widget.archive
              ? context.tr("Archive resource?")
              : item == null
              ? context.tr("Add resource")
              : context.tr("Edit resource"),
        ),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              if (!current)
                Text(
                  context.tr(
                    "This course is no longer available. Reopen Resources.",
                  ),
                )
              else ...[
                Text('${course.code} · ${course.title} · ${course.term}'),
                if (widget.archive) ...[
                  Text(
                    context.tr("This will hide the resource from this course."),
                  ),
                  Text(
                    item!.url ?? item.notes,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                ] else ...[
                  Text(context.tr("Add a link, a text note or both.")),
                  TextField(
                    key: const ValueKey('resource-url'),
                    controller: _link,
                    enabled: !_busy && !_reload,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: context.tr("URL"),
                      hintText: 'https://example.org',
                    ),
                  ),
                  TextField(
                    key: const ValueKey('resource-notes'),
                    controller: _notes,
                    enabled: !_busy && !_reload,
                    minLines: 3,
                    maxLines: 8,
                    keyboardType: TextInputType.multiline,
                    decoration: InputDecoration(
                      labelText: context.tr("Text note"),
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
                if (_error != null)
                  AppErrorBanner(key: _banner, message: _error!),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(context.tr("Cancel")),
          ),
          if (current && _reload)
            FilledButton(
              onPressed: () {
                ref.invalidate(courseMaterialsProvider(course.metadata.id));
                Navigator.pop(context);
              },
              child: Text(context.tr("Reload saved data")),
            )
          else if (current)
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(
                _busy
                    ? context.tr("Saving…")
                    : widget.archive
                    ? context.tr("Archive")
                    : context.tr("Save resource"),
              ),
            ),
        ],
      ),
    );
  }
}
