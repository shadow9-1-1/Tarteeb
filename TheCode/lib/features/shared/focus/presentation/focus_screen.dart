import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/app_button.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../../settings/application/settings_providers.dart';
import '../../settings/domain/app_settings.dart';
import '../../tasks/domain/task_mode.dart';
import '../application/focus_timer_view_model.dart';
import '../domain/focus_timer.dart';
import 'focus_duration_form.dart';
import 'focus_session_history.dart';

class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({
    required this.mode,
    this.taskId,
    this.study,
    this.canStart = true,
    super.key,
  });
  final TaskMode mode;
  final String? taskId;
  final FocusStudyLink? study;
  final bool canStart;
  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  FocusPhase _phase = FocusPhase.focus;
  final _durationStorage = PageStorageBucket();
  @override
  Widget build(BuildContext context) {
    final model = ref.watch(focusTimerViewModelProvider);
    if (model == null) {
      return const SliverToBoxAdapter(child: Text('Focus timer unavailable.'));
    }
    final settings = ref.watch(focusSettingsProvider);
    final refreshing =
        ref.watch(accountSettingsStateProvider).asData?.value.fromCache ??
        false;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: StreamBuilder<FocusTimerState>(
          stream: model.changes,
          initialData: model.state,
          builder: (context, _) {
            final state = model.state;
            final savedTimer = state.timer;
            final study = widget.mode == TaskMode.campus ? widget.study : null;
            final otherModeLink =
                savedTimer?.mode != widget.mode &&
                (savedTimer?.taskLink != null || savedTimer?.studyLink != null);
            final timer =
                (otherModeLink ||
                        study != null ||
                        savedTimer?.studyLink != null) &&
                    savedTimer?.status == TimerStatus.finished &&
                    !savedTimer!.pendingRecord
                ? null
                : savedTimer;
            if (timer?.studyLink != null && widget.mode != TaskMode.campus) {
              return Column(
                children: [
                  const Text(
                    'A Campus study timer is active or waiting to save.',
                  ),
                  TextButton(
                    onPressed: () => context.go('/campus/focus'),
                    child: const Text('Open Campus focus'),
                  ),
                ],
              );
            }
            if (timer?.taskLink != null && widget.mode != TaskMode.personal) {
              return Column(
                children: [
                  const Text(
                    'A Personal task focus session is active or waiting to save.',
                  ),
                  TextButton(
                    onPressed: () => context.go('/personal/focus'),
                    child: const Text('Open Personal focus'),
                  ),
                ],
              );
            }
            final pending = timer?.pendingRecord == true;
            final active =
                timer != null && timer.status != TimerStatus.finished;
            final enabled = state.ready && !state.busy;
            final preferences = settings.asData?.value;
            final seconds = timer == null
                ? (study?.minutes ??
                          (preferences == null
                              ? 0
                              : _phase.minutes(preferences))) *
                      60
                : (timer.remainingAt(model.now).inMilliseconds / 1000).ceil();
            final phase = study == null ? _phase : FocusPhase.focus;
            final label = timer?.phase.label ?? phase.label;
            final linked = timer?.studyLink ?? (timer == null ? study : null);
            final status = timer?.status.name ?? 'ready';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Focus timer',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 16),
                if (state.owner == null)
                  const Text('Sign in to use your timer.'),
                if (state.busy)
                  const LinearProgressIndicator(
                    semanticsLabel: 'Saving or restoring timer',
                  ),
                if (linked != null) ...[
                  Text(
                    linked.courseLabel,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text('Study session · ${linked.minutes} min'),
                ],
                if (study != null &&
                    timer != null &&
                    timer.studyLink?.id != study.id)
                  const Text(
                    'Finish the current timer before starting this study session.',
                  ),
                if (state.message != null && !otherModeLink) ...[
                  Semantics(liveRegion: true, child: Text(state.message!)),
                  if (!state.ready && !state.busy)
                    Wrap(
                      spacing: 8,
                      children: [
                        AppButton(
                          label: 'Retry timer',
                          onPressed: () =>
                              model.configure(state.owner, reload: true),
                        ),
                        AppButton(
                          label: 'Reset saved timer',
                          variant: AppButtonVariant.secondary,
                          onPressed: model.reset,
                        ),
                      ],
                    ),
                ],
                if (timer != null)
                  Text(
                    '${timer.mode == TaskMode.campus ? 'Campus' : 'Personal'} · $label',
                  ),
                if (timer?.taskLink != null)
                  Text('Linked task: ${timer!.taskLink!.title}'),
                Semantics(liveRegion: true, child: Text('$label $status')),
                Semantics(
                  label:
                      '$label time remaining: ${seconds ~/ 60} minutes ${seconds % 60} seconds',
                  excludeSemantics: true,
                  child: Text(
                    '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}',
                    key: const ValueKey('timer-remaining'),
                    style: Theme.of(context).textTheme.displaySmall,
                  ),
                ),
                const SizedBox(height: 16),
                if (pending)
                  AppButton(
                    label: 'Retry saving session',
                    onPressed: enabled ? model.retrySession : null,
                  )
                else if (active)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      AppButton(
                        label: timer.status == TimerStatus.paused
                            ? 'Resume'
                            : 'Pause',
                        onPressed: !enabled
                            ? null
                            : timer.status == TimerStatus.paused
                            ? model.resume
                            : model.pause,
                      ),
                      AppButton(
                        label: 'Finish',
                        variant: AppButtonVariant.secondary,
                        onPressed: enabled ? model.finish : null,
                      ),
                    ],
                  )
                else ...[
                  if (study == null)
                    DropdownButtonFormField<FocusPhase>(
                      initialValue: _phase,
                      decoration: const InputDecoration(
                        labelText: 'Timer type',
                      ),
                      isExpanded: true,
                      itemHeight: null,
                      items: [
                        for (final phase in FocusPhase.values)
                          DropdownMenuItem(
                            value: phase,
                            child: Text(phase.label),
                          ),
                      ],
                      onChanged: enabled
                          ? (phase) => setState(() {
                              _phase = phase!;
                            })
                          : null,
                    ),
                  const SizedBox(height: 12),
                  AppButton(
                    label: 'Start ${phase.label.toLowerCase()}',
                    onPressed:
                        enabled &&
                            (preferences != null || study != null) &&
                            (phase != FocusPhase.focus || widget.canStart)
                        ? () => model.start(
                            widget.mode,
                            phase,
                            preferences ?? FocusSettings.defaults,
                            study: study,
                            taskId: phase == FocusPhase.focus
                                ? widget.taskId
                                : null,
                          )
                        : null,
                  ),
                ],
                const SizedBox(height: 16),
                const Text(
                  'One timer per account on this device. Running timers continue while the app is closed; paused timers stay paused.',
                ),
                const SizedBox(height: 16),
                if (study != null)
                  const Text(
                    'This session uses its planned duration. Your timer preferences stay the same.',
                  )
                else if (preferences != null)
                  ExpansionTile(
                    key: const PageStorageKey('focus-durations'),
                    enabled: !refreshing,
                    title: const Text('Configure durations'),
                    children: [
                      PageStorage(
                        bucket: _durationStorage,
                        child: FocusDurationForm(
                          key: ValueKey(state.owner),
                          settings: preferences,
                          onSave: (value) =>
                              ref.read(settingsActionsProvider).setFocus(value),
                        ),
                      ),
                    ],
                  )
                else if (settings.hasError) ...[
                  const Text('Durations could not be loaded.'),
                  AppButton(
                    label: 'Retry durations',
                    onPressed: () => ref.invalidate(focusSettingsProvider),
                  ),
                ] else
                  const LinearProgressIndicator(
                    semanticsLabel: 'Loading durations',
                  ),
                const SizedBox(height: 24),
                FocusSessionHistory(mode: widget.mode),
              ],
            );
          },
        ),
      ),
    );
  }
}
