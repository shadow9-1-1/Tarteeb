import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_confirmation_sheet.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../application/course_file_view_model.dart';
import '../domain/course_file.dart';

String _size(BuildContext context, int bytes) => bytes < 1024
    ? context.tr('{0} bytes', [bytes])
    : context.tr('{0} KiB', [(bytes / 1024).ceil()]);

class CourseFilesSection extends ConsumerWidget {
  const CourseFilesSection({required this.courseId, super.key});
  final String courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = courseFileViewModelProvider(courseId);
    final state = ref.watch(provider);
    final model = ref.read(provider.notifier);
    final files = ref.watch(courseFilesProvider(courseId));
    final disabled = state.busy || state.name != null;
    final message = switch (state.action) {
      FileAction.picking => 'Choosing file…',
      FileAction.uploading => 'Uploading file…',
      FileAction.downloading => 'Saving a copy…',
      FileAction.removing => 'Removing file…',
      FileAction.uploaded => 'File attached.',
      FileAction.saved => 'Copy saved.',
      FileAction.removed => 'File removed.',
      FileAction.cancelled => 'Selection cancelled.',
      FileAction.failed => switch (state.problem!) {
        FileProblem.size => 'Choose a nonempty file up to 5 MiB.',
        FileProblem.format =>
          'Choose a PDF, JPEG or PNG with a matching extension.',
        FileProblem.name => 'Use a simple filename of up to 120 characters.',
        FileProblem.access => 'Check your account and choose an active course.',
        FileProblem.missing => 'File unavailable. Refresh resources.',
        FileProblem.conflict =>
          'File changed. Refresh resources before continuing.',
        FileProblem.picker => 'Could not read this file. Choose another file.',
        FileProblem.save =>
          'Could not save a copy. Check device storage and retry.',
        FileProblem.transfer =>
          'Transfer not confirmed. Check your connection and retry.',
      },
      _ => null,
    };
    final theme = Theme.of(context);
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              if (state.name == null)
                OutlinedButton.icon(
                  onPressed: state.busy ? null : model.pick,
                  icon: const Icon(Icons.attach_file),
                  label: Text(context.tr('Attach file')),
                ),
              Text(
                context.tr('PDF, JPEG or PNG · Up to 5 MiB per file'),
                style: theme.textTheme.bodySmall,
              ),
              if (state.name case final name?)
                Card.outlined(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Text(name, style: theme.textTheme.titleMedium),
                        Text(_size(context, state.size!)),
                        Text(
                          context.tr(
                            'Private to your account. Only upload materials you have permission to store.',
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: state.busy ? null : model.upload,
                              icon: const Icon(Icons.cloud_upload_outlined),
                              label: Text(
                                context.tr(
                                  state.problem == null
                                      ? 'Upload file'
                                      : 'Retry upload',
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: state.busy ? null : model.cancel,
                              child: Text(context.tr('Cancel')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              if (state.busy) const LinearProgressIndicator(),
              if (message != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    context.tr(message),
                    style: state.problem != null
                        ? TextStyle(color: theme.colorScheme.error)
                        : null,
                  ),
                ),
              if (files.isLoading)
                LinearProgressIndicator(
                  semanticsLabel: context.tr('Loading files'),
                ),
              if (files.hasError)
                AppErrorBanner(
                  message: context.tr('Could not load files.'),
                  actionLabel: context.tr('Retry'),
                  onAction: () => ref.invalidate(courseFilesProvider(courseId)),
                ),
              const SizedBox(height: 4),
            ],
          ),
        ),
        if (files.asData?.value case final rows?)
          LazySectionRows(
            count: rows.length,
            builder: (context, index) {
              final file = rows[index];
              return Card(
                key: ValueKey('material-${file.id}'),
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Row(
                        children: [
                          Icon(
                            file.type == 'application/pdf'
                                ? Icons.picture_as_pdf_outlined
                                : Icons.image_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              file.name,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${_size(context, file.size)} · ${MaterialLocalizations.of(context).formatShortDate(file.createdAt.toLocal())}',
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: disabled
                                ? null
                                : () => model.download(file),
                            icon: const Icon(Icons.download_outlined),
                            label: Text(context.tr('Save a copy')),
                          ),
                          IconButton(
                            tooltip: context.tr('Remove file'),
                            icon: const Icon(Icons.delete_outline),
                            onPressed: disabled
                                ? null
                                : () async {
                                    final confirmed =
                                        await showAppConfirmationSheet(
                                          context: context,
                                          title: context.tr('Remove file?'),
                                          message: context.tr(
                                            'Permanently remove {0} from this course? Saved copies will remain on your device.',
                                            [file.name],
                                          ),
                                          confirmLabel: context.tr(
                                            'Remove file',
                                          ),
                                          cancelLabel: context.tr('Cancel'),
                                          destructive: true,
                                        );
                                    if (confirmed &&
                                        context.mounted &&
                                        identical(
                                          ref.read(provider.notifier),
                                          model,
                                        )) {
                                      await model.remove(file);
                                    }
                                  },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
