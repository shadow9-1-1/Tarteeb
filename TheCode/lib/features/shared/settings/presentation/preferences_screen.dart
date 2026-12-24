import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/planner_background.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../application/account_settings_view_model.dart';
import '../domain/app_settings.dart';
import '../domain/profile_preferences.dart';
import 'profile_name_field.dart';
import 'language_menu.dart';
import 'settings_sync_status.dart';

class PreferencesScreen extends StatelessWidget {
  const PreferencesScreen({
    required this.model,
    required this.onBack,
    required this.onSignOut,
    this.accountActions,
    super.key,
  });
  final Widget? accountActions;
  final AccountSettingsViewModel model;
  final VoidCallback onBack, onSignOut;
  @override
  Widget build(BuildContext context) => StreamBuilder<AccountSettingsState>(
    stream: model.changes,
    initialData: model.state,
    builder: (context, _) {
      // The local snapshot deliberately omits profile identity. Create the draft
      // only once the full profile has arrived, including on a direct link.
      if (!model.state.confirmed) {
        return PreferencesRestoreScreen(
          model: model,
          onSignOut: onSignOut,
          onBack: onBack,
        );
      }
      return _PreferencesForm(
        key: ValueKey(model.repository.ownerId),
        accountActions: accountActions,
        model: model,
        onBack: onBack,
        onSignOut: onSignOut,
      );
    },
  );
}

class _PreferencesForm extends StatefulWidget {
  const _PreferencesForm({
    required this.accountActions,
    required this.model,
    required this.onBack,
    required this.onSignOut,
    super.key,
  });
  final Widget? accountActions;
  final AccountSettingsViewModel model;
  final VoidCallback onBack, onSignOut;
  @override
  State<_PreferencesForm> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<_PreferencesForm> {
  final _form = GlobalKey<FormState>();
  late final List<TextEditingController> _numbers;
  late final TextEditingController _zone, _name;
  late ThemePreference _theme;
  late bool _notifications, _breaks, _sessions, _sound;
  bool _edited = false;
  bool _savedHere = false;
  bool _leaving = false;
  @override
  void initState() {
    super.initState();
    final settings = widget.model.state.settings;
    _name = TextEditingController(text: settings.displayName);
    _theme = settings.theme;
    _notifications = settings.notificationsEnabled;
    _zone = TextEditingController(text: settings.timeZone);
    _numbers = [
      settings.focus.sessionMinutes,
      settings.focus.shortBreakMinutes,
      settings.focus.longBreakMinutes,
      settings.focus.sessionsBeforeLongBreak,
    ].map((value) => TextEditingController(text: '$value')).toList();
    _breaks = settings.focus.autoStartBreaks;
    _sessions = settings.focus.autoStartSessions;
    _sound = settings.focus.soundEnabled;
  }

  @override
  void dispose() {
    for (final controller in [..._numbers, _zone, _name]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _edit(VoidCallback change) => setState(() {
    _edited = true;
    change();
  });
  Future<void> _leave() async {
    if (_leaving || widget.model.state.saving) return;
    _leaving = true;
    final owner = widget.model.repository.ownerId;
    final discard =
        !_edited ||
        await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                scrollable: true,
                title: Text(context.tr("Discard unsaved changes?")),
                content: Text(
                  context.tr(
                    "Your saved profile and preferences will stay as they were.",
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(context.tr("Keep editing")),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(context.tr("Discard changes")),
                  ),
                ],
              ),
            ) ==
            true;
    _leaving = false;
    if (mounted && discard && owner == widget.model.repository.ownerId) {
      widget.onBack();
    }
  }

  Future<void> _save() async {
    if (widget.model.state.saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final saved = await widget.model.save(
      PreferencesPatch(
        displayName: _name.text,
        theme: _theme,
        notificationsEnabled: _notifications,
        timeZone: _zone.text.trim(),
        focus: FocusSettings(
          sessionMinutes: int.parse(_numbers[0].text.trim()),
          shortBreakMinutes: int.parse(_numbers[1].text.trim()),
          longBreakMinutes: int.parse(_numbers[2].text.trim()),
          sessionsBeforeLongBreak: int.parse(_numbers[3].text.trim()),
          autoStartBreaks: _breaks,
          autoStartSessions: _sessions,
          soundEnabled: _sound,
        ),
      ),
    );
    if (mounted && saved) {
      setState(() {
        _name.text = widget.model.state.settings.displayName;
        _edited = false;
        _savedHere = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.model.state;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr("Preferences")),
          leading: IconButton(
            tooltip: context.tr("Back"),
            icon: const Icon(Icons.arrow_back),
            onPressed: state.saving ? null : _leave,
          ),
          actions: [
            const LanguageMenu(),
            IconButton(
              tooltip: context.tr("Sign out"),
              icon: const Icon(Icons.logout),
              onPressed: widget.onSignOut,
            ),
          ],
        ),
        body: PlannerBackground(
          child: SafeArea(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(AppSpacing.page),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          context.tr(
                            "Your preferences are saved to your private profile. This device keeps a copy for faster startup.",
                          ),
                        ),
                        SettingsSyncStatus(model: widget.model),
                        const SizedBox(height: AppSpacing.md),
                        ProfileNameField(
                          controller: _name,
                          enabled: !state.saving,
                          onChanged: (_) => _edit(() {}),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        DropdownButtonFormField<ThemePreference>(
                          isExpanded: true,
                          itemHeight: null,
                          initialValue: _theme,
                          decoration: InputDecoration(
                            labelText: context.tr("Theme"),
                          ),
                          items: [
                            for (final theme in ThemePreference.values)
                              DropdownMenuItem(
                                value: theme,
                                child: Text(switch (theme) {
                                  ThemePreference.system => context.tr(
                                    "System",
                                  ),
                                  ThemePreference.light => context.tr("Light"),
                                  ThemePreference.dark => context.tr("Dark"),
                                }),
                              ),
                          ],
                          onChanged: state.saving
                              ? null
                              : (value) => _edit(() => _theme = value!),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          label: context.tr("Time zone"),
                          controller: _zone,
                          enabled: !state.saving,
                          helperText: context.tr(
                            "IANA name, for example Africa/Cairo",
                          ),
                          onChanged: (_) => _edit(() {}),
                          validator: (value) =>
                              ProfilePreferences.validTimeZone(
                                (value ?? '').trim(),
                              )
                              ? null
                              : context.tr("Enter a valid IANA time zone."),
                        ),
                        const Divider(height: 32),
                        PreferenceSwitch(
                          label: context.tr("Notifications"),
                          subtitle: context.tr(
                            "Pause or resume this device’s saved reminders. Permission is requested when you save a reminder.",
                          ),
                          value: _notifications,
                          onChanged: state.saving
                              ? null
                              : (value) => _edit(() => _notifications = value),
                        ),
                        const Divider(height: 32),
                        Text(
                          context.tr("Focus preferences"),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        for (var i = 0; i < _numbers.length; i++) ...[
                          const SizedBox(height: AppSpacing.md),
                          AppTextField(
                            label: [
                              context.tr("Session minutes"),
                              context.tr("Short break minutes"),
                              context.tr("Long break minutes"),
                              context.tr("Sessions before long break"),
                            ][i],
                            controller: _numbers[i],
                            enabled: !state.saving,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => _edit(() {}),
                            validator: (value) {
                              final parsed = int.tryParse((value ?? '').trim());
                              final max = [180, 60, 60, 12][i];
                              return parsed != null &&
                                      parsed >= 1 &&
                                      parsed <= max
                                  ? null
                                  : context.tr(
                                      "Enter a whole number from 1 to {0}.",
                                      [max],
                                    );
                            },
                          ),
                        ],
                        PreferenceSwitch(
                          label: context.tr("Auto-start breaks"),
                          value: _breaks,
                          onChanged: state.saving
                              ? null
                              : (value) => _edit(() => _breaks = value),
                        ),
                        PreferenceSwitch(
                          label: context.tr("Auto-start sessions"),
                          value: _sessions,
                          onChanged: state.saving
                              ? null
                              : (value) => _edit(() => _sessions = value),
                        ),
                        PreferenceSwitch(
                          label: context.tr("Sound"),
                          value: _sound,
                          onChanged: state.saving
                              ? null
                              : (value) => _edit(() => _sound = value),
                        ),
                        if (state.message != null)
                          AppErrorBanner(message: state.message!),
                        if (state.saved && _savedHere && !_edited)
                          Semantics(
                            liveRegion: true,
                            child: Text(context.tr("Preferences saved.")),
                          ),
                        const SizedBox(height: AppSpacing.md),
                        AppButton(
                          label: context.tr("Save preferences"),
                          loadingLabel: context.tr("Saving preferences"),
                          isLoading: state.saving,
                          onPressed: _save,
                        ),
                        if (!state.saving) ?widget.accountActions,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PreferenceSwitch extends StatelessWidget {
  const PreferenceSwitch({
    required this.label,
    required this.value,
    this.subtitle,
    this.onChanged,
    super.key,
  });
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: subtitle == null ? null : Text(subtitle!),
    value: value,
    onChanged: onChanged,
  );
}

class PreferencesRestoreScreen extends StatelessWidget {
  const PreferencesRestoreScreen({
    required this.model,
    required this.onSignOut,
    this.onBack,
    super.key,
  });
  final AccountSettingsViewModel model;
  final VoidCallback onSignOut;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => StreamBuilder<AccountSettingsState>(
    stream: model.changes,
    initialData: model.state,
    builder: (context, _) => Scaffold(
      appBar: onBack == null
          ? null
          : AppBar(
              title: Text(context.tr("Preferences")),
              leading: BackButton(onPressed: onBack),
            ),
      body: PlannerBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.page),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (model.state.fromCache) ...[
                    if (model.state.status == AccountSettingsStatus.refreshing)
                      Text(context.tr("Checking for updated preferences")),
                    SettingsSyncStatus(model: model),
                  ] else if (model.state.status == AccountSettingsStatus.failed)
                    AppErrorBanner(
                      message: model.state.message!,
                      actionLabel: context.tr("Retry"),
                      onAction: model.restore,
                    )
                  else if (model.state.ready)
                    Text(context.tr("Preferences restored."))
                  else ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: AppSpacing.md),
                    Text(context.tr("Restoring your preferences")),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    label: context.tr("Sign out"),
                    variant: AppButtonVariant.text,
                    onPressed: onSignOut,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
