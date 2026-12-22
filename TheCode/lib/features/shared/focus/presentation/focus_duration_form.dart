import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../settings/domain/app_settings.dart';

class FocusDurationForm extends StatefulWidget {
  const FocusDurationForm({
    required this.settings,
    required this.onSave,
    super.key,
  });
  final FocusSettings settings;
  final Future<void> Function(FocusSettings) onSave;
  @override
  State<FocusDurationForm> createState() => _FocusDurationFormState();
}

class _FocusDurationFormState extends State<FocusDurationForm> {
  final _form = GlobalKey<FormState>();
  late final List<TextEditingController> _fields;
  bool _busy = false, _edited = false;
  String? _message;
  List<int> get _values => [
    widget.settings.sessionMinutes,
    widget.settings.shortBreakMinutes,
    widget.settings.longBreakMinutes,
  ];
  @override
  void initState() {
    super.initState();
    _fields = _values.map((n) => TextEditingController(text: '$n')).toList();
  }

  @override
  void didUpdateWidget(FocusDurationForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_edited && !_busy) {
      for (var i = 0; i < _fields.length; i++) {
        if (_fields[i].text != '${_values[i]}') {
          _fields[i].text = '${_values[i]}';
        }
      }
    }
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final current = widget.settings;
      await widget.onSave(
        FocusSettings(
          sessionMinutes: int.parse(_fields[0].text.trim()),
          shortBreakMinutes: int.parse(_fields[1].text.trim()),
          longBreakMinutes: int.parse(_fields[2].text.trim()),
          sessionsBeforeLongBreak: current.sessionsBeforeLongBreak,
          autoStartBreaks: current.autoStartBreaks,
          autoStartSessions: current.autoStartSessions,
          soundEnabled: current.soundEnabled,
        ),
      );
      if (mounted) {
        setState(() {
          _edited = false;
          _message = context.tr("Durations saved for your next timer.");
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = context.tr("Durations could not be saved. Try again.");
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr(
            "Changes apply to the next timer. Choose and start each focus or break timer below.",
          ),
        ),
        for (final (index, label, max) in [
          (0, context.tr("Focus minutes"), 180),
          (1, context.tr("Short break minutes"), 60),
          (2, context.tr("Long break minutes"), 60),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: AppTextField(
              label: label,
              controller: _fields[index],
              keyboardType: TextInputType.number,
              enabled: !_busy,
              onChanged: (_) => setState(() {
                _edited = true;
                _message = null;
              }),
              validator: (text) {
                final value = int.tryParse((text ?? '').trim());
                return value == null || value < 1 || value > max
                    ? context.tr("Enter a whole number from 1 to {0}.", [max])
                    : null;
              },
            ),
          ),
        if (_message != null)
          Semantics(liveRegion: true, child: Text(_message!)),
        AppButton(
          label: context.tr("Save durations"),
          onPressed: _save,
          isLoading: _busy,
        ),
      ],
    ),
  );
}
