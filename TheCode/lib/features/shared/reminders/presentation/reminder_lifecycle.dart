import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../calendar/application/calendar_view_model.dart';
import '../../calendar/domain/calendar_repository.dart';
import '../../planning/application/planning_revision.dart';
import '../../tasks/domain/task_mode.dart';
import '../application/reminder_controller.dart';

/// Reconcile at authentication/settings boundaries and on foreground return.
class ReminderLifecycle extends ConsumerStatefulWidget {
  const ReminderLifecycle({
    required this.owner,
    required this.enabled,
    required this.timeZone,
    required this.child,
    super.key,
  });
  final String? owner;
  final bool enabled;
  final String timeZone;
  final Widget child;
  @override
  ConsumerState<ReminderLifecycle> createState() => _ReminderLifecycleState();
}

class _ReminderLifecycleState extends ConsumerState<ReminderLifecycle>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(reminderControllerProvider)?.refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(reminderControllerProvider);
    if (controller == null) return widget.child;
    CalendarRepository? sources;
    if (widget.owner != null) {
      try {
        sources = ref.watch(calendarRepositoryProvider);
      } catch (_) {
        /* Wait for a ready account. */
      }
    }
    final selected = sources;
    // Provider/stream notifications must not fire during the widget build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          controller.configure(
            owner: widget.owner,
            enabled: widget.enabled,
            timeZone: widget.timeZone,
            sources: selected,
          ),
        );
      }
    });
    for (final mode in TaskMode.values) {
      ref.listen(
        planningRevisionProvider(mode),
        (_, next) => unawaited(controller.sourceChanged(mode)),
      );
    }
    final state =
        ref.watch(reminderStateProvider).asData?.value ?? controller.state;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          if (state.message != null &&
              !state.inputError &&
              widget.owner != null)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * 0.35,
              ),
              child: SingleChildScrollView(
                child: SafeArea(
                  bottom: false,
                  child: Material(
                    child: AppErrorBanner(
                      message: state.message!,
                      actionLabel: context.tr("Retry reminders"),
                      onAction: state.busy ? null : controller.refresh,
                    ),
                  ),
                ),
              ),
            ),
          Expanded(child: widget.child),
        ],
      ),
    );
  }
}
