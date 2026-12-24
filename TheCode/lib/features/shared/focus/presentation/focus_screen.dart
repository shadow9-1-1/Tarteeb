import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/theme/app_theme.dart';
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
      return SliverToBoxAdapter(
        child: Text(context.tr("Focus timer unavailable.")),
      );
    }
    final settings = ref.watch(focusSettingsProvider);
    final refreshing =
        ref.watch(accountSettingsStateProvider).asData?.value.fromCache ??
        false;
    return SliverToBoxAdapter(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: StreamBuilder<FocusTimerState>(
              stream: model.changes,
              initialData: model.state,
              builder: (context, _) {
                final state = model.state;
                final savedTimer = state.timer;
                final study = widget.mode == TaskMode.campus
                    ? widget.study
                    : null;
                final otherModeLink =
                    savedTimer?.mode != widget.mode &&
                    (savedTimer?.taskLink != null ||
                        savedTimer?.studyLink != null);
                final timer =
                    (otherModeLink ||
                            study != null ||
                            savedTimer?.studyLink != null) &&
                        savedTimer?.status == TimerStatus.finished &&
                        !savedTimer!.pendingRecord
                    ? null
                    : savedTimer;
                if (timer?.studyLink != null &&
                    widget.mode != TaskMode.campus) {
                  return Column(
                    children: [
                      Text(
                        context.tr(
                          "A study timer is active or waiting to save.",
                        ),
                      ),
                      TextButton(
                        onPressed: () => context.go('/campus/focus'),
                        child: Text(context.tr("Open study focus")),
                      ),
                    ],
                  );
                }
                if (timer?.taskLink != null &&
                    widget.mode != TaskMode.personal) {
                  return Column(
                    children: [
                      Text(
                        context.tr(
                          "A task focus session is active or waiting to save.",
                        ),
                      ),
                      TextButton(
                        onPressed: () => context.go('/personal/focus'),
                        child: Text(context.tr("Open task focus")),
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
                    : (timer.remainingAt(model.now).inMilliseconds / 1000)
                          .ceil();
                final phase = study == null ? _phase : FocusPhase.focus;
                final label = context.tr(timer?.phase.label ?? phase.label);
                final linked =
                    timer?.studyLink ?? (timer == null ? study : null);
                final status = switch (timer?.status) {
                  null => context.tr('{0} ready', [label]),
                  TimerStatus.running => context.tr('{0} running', [label]),
                  TimerStatus.paused => context.tr('{0} paused', [label]),
                  TimerStatus.finished => context.tr('{0} finished', [label]),
                };
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.tr("Focus timer"),
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 16),
                    if (state.owner == null)
                      Text(context.tr("Sign in to use your timer.")),
                    if (state.busy)
                      LinearProgressIndicator(
                        semanticsLabel: context.tr("Saving or restoring timer"),
                      ),
                    if (linked != null) ...[
                      Text(
                        linked.courseLabel,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        context.tr("Study session · {0} min", [linked.minutes]),
                      ),
                    ],
                    if (study != null &&
                        timer != null &&
                        timer.studyLink?.id != study.id)
                      Text(
                        context.tr(
                          "Finish the current timer before starting this study session.",
                        ),
                      ),
                    if (state.message != null && !otherModeLink) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(context.feedback(state.message!)),
                      ),
                      if (!state.ready && !state.busy)
                        Wrap(
                          spacing: 8,
                          children: [
                            AppButton(
                              label: context.tr("Retry timer"),
                              onPressed: () =>
                                  model.configure(state.owner, reload: true),
                            ),
                            AppButton(
                              label: context.tr("Reset saved timer"),
                              variant: AppButtonVariant.secondary,
                              onPressed: model.reset,
                            ),
                          ],
                        ),
                    ],
                    if (timer != null)
                      Text(
                        context.tr('{0} · {1}', [
                          timer.mode == TaskMode.campus
                              ? context.tr("Study")
                              : context.tr("Tasks"),
                          label,
                        ]),
                      ),
                    if (timer?.taskLink != null)
                      Text(
                        context.tr("Linked task: {0}", [
                          timer!.taskLink!.title,
                        ]),
                      ),
                    Card(
                      color: AppTheme.charcoal,
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                status,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleMedium!
                                    .copyWith(color: Colors.white),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Semantics(
                              label: context.tr(
                                "{0} time remaining: {1} minutes {2} seconds",
                                [label, seconds ~/ 60, seconds % 60],
                              ),
                              excludeSemantics: true,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}',
                                  key: const ValueKey('timer-remaining'),
                                  textDirection: TextDirection.ltr,
                                  maxLines: 1,
                                  style: Theme.of(context)
                                      .textTheme
                                      .displayLarge!
                                      .copyWith(
                                        color: Colors.white,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            ExcludeSemantics(
                              child: LinearProgressIndicator(
                                value: timer == null
                                    ? 1
                                    : (timer
                                                  .remainingAt(model.now)
                                                  .inMilliseconds /
                                              timer.durationMilliseconds)
                                          .clamp(0.0, 1.0),
                                color: AppTheme.sky,
                                backgroundColor: Colors.white24,
                                minHeight: 6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (pending)
                      AppButton(
                        label: context.tr("Retry saving session"),
                        onPressed: enabled ? model.retrySession : null,
                      )
                    else if (active)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          AppButton(
                            label: timer.status == TimerStatus.paused
                                ? context.tr("Resume")
                                : context.tr("Pause"),
                            onPressed: !enabled
                                ? null
                                : timer.status == TimerStatus.paused
                                ? model.resume
                                : model.pause,
                          ),
                          AppButton(
                            label: context.tr("Finish"),
                            variant: AppButtonVariant.secondary,
                            onPressed: enabled ? model.finish : null,
                          ),
                        ],
                      )
                    else ...[
                      if (study == null)
                        DropdownButtonFormField<FocusPhase>(
                          initialValue: _phase,
                          decoration: InputDecoration(
                            labelText: context.tr("Timer type"),
                          ),
                          isExpanded: true,
                          itemHeight: null,
                          items: [
                            for (final phase in FocusPhase.values)
                              DropdownMenuItem(
                                value: phase,
                                child: Text(context.tr(phase.label)),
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
                        label: context.tr("Start {0}", [
                          context.tr(phase.label.toLowerCase()),
                        ]),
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
                    Text(
                      context.tr(
                        "One timer per account on this device. Running timers continue while the app is closed; paused timers stay paused.",
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (study != null)
                      Text(
                        context.tr(
                          "This session uses its planned duration. Your timer preferences stay the same.",
                        ),
                      )
                    else if (preferences != null)
                      ExpansionTile(
                        key: const PageStorageKey('focus-durations'),
                        enabled: !refreshing,
                        title: Text(context.tr("Configure durations")),
                        children: [
                          PageStorage(
                            bucket: _durationStorage,
                            child: FocusDurationForm(
                              key: ValueKey(state.owner),
                              settings: preferences,
                              onSave: (value) => ref
                                  .read(settingsActionsProvider)
                                  .setFocus(value),
                            ),
                          ),
                        ],
                      )
                    else if (settings.hasError) ...[
                      Text(context.tr("Durations could not be loaded.")),
                      AppButton(
                        label: context.tr("Retry durations"),
                        onPressed: () => ref.invalidate(focusSettingsProvider),
                      ),
                    ] else
                      LinearProgressIndicator(
                        semanticsLabel: context.tr("Loading durations"),
                      ),
                    const SizedBox(height: 24),
                    FocusSessionHistory(mode: widget.mode),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
