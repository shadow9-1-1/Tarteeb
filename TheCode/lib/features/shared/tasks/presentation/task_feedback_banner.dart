import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/app_success_banner.dart';
import '../application/task_feedback_view_model.dart';
import '../domain/task_mode.dart';

class TaskFeedbackBanner extends ConsumerWidget {
  const TaskFeedbackBanner({required this.mode, super.key});
  final TaskMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final message = ref.watch(taskFeedbackProvider(mode));
    if (message == null) return const SizedBox.shrink();
    return AppSuccessBanner(
      message: context.feedback(message),
      onDismiss: () => ref.read(taskFeedbackProvider(mode).notifier).clear(),
    );
  }
}
