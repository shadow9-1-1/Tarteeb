import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../tasks/domain/task.dart';

import '../domain/content_query.dart';

/// Reusable draft form: invalid input never replaces the applied results.
class ContentFilterForm extends StatefulWidget {
  const ContentFilterForm({
    required this.query,
    required this.onApply,
    required this.onClear,
    super.key,
  });
  final ContentQuery query;
  final ValueChanged<ContentQuery> onApply;
  final VoidCallback onClear;
  @override
  State<ContentFilterForm> createState() => _ContentFilterFormState();
}

class _ContentFilterFormState extends State<ContentFilterForm> {
  late final _text = TextEditingController(text: widget.query.text);
  late final _from = TextEditingController(text: widget.query.from);
  late final _until = TextEditingController(text: widget.query.until);

  late TaskStatus? _status = widget.query.status;
  late TaskPriority? _priority = widget.query.priority;
  String? _error;
  @override
  void dispose() {
    _text.dispose();
    _from.dispose();
    _until.dispose();
    super.dispose();
  }

  void _apply() {
    final query = ContentQuery(
      text: _text.text.trim(),

      status: _status,
      priority: _priority,
      from: _from.text.trim().isEmpty ? null : _from.text.trim(),
      until: _until.text.trim().isEmpty ? null : _until.text.trim(),
    );
    setState(() => _error = query.error);
    if (_error == null) {
      FocusScope.of(context).unfocus();
      widget.onApply(query);
    }
  }

  Widget _select<T>(
    double width,
    String label,
    T? value,
    List<T> options,
    String Function(T) text,
    ValueChanged<T?> onChanged,
  ) => SizedBox(
    width: width,
    child: DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem(value: null, child: Text(context.tr("All"))),
        for (final option in options)
          DropdownMenuItem(value: option, child: Text(text(option))),
      ],
      onChanged: onChanged,
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _text,
        maxLength: 200,
        decoration: InputDecoration(
          labelText: context.tr("Search content"),
          hintText: context.tr("Title, notes, tags or course"),
          prefixIcon: const Icon(Icons.search),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(100),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(100),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.primary,
              width: 2,
            ),
          ),
        ),
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _apply(),
      ),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, constraints) {
          final available = constraints.maxWidth;
          final scaled =
              available * 14 / MediaQuery.textScalerOf(context).scale(14);
          final columns = scaled >= 940
              ? 5
              : scaled >= 580
              ? 3
              : scaled >= 332
              ? 2
              : 1;
          final width = (available - 12 * (columns - 1)) / columns;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _select(
                width,
                context.tr("Status"),
                _status,
                TaskStatus.values,
                (status) => context.tr(status.label),
                (value) => setState(() => _status = value),
              ),
              _select(
                width,
                context.tr("Priority"),
                _priority,
                TaskPriority.values,
                (priority) => context.tr(priority.label),
                (value) => setState(() => _priority = value),
              ),
              for (final (label, controller) in [
                (context.tr("From date"), _from),
                (context.tr("Through date"), _until),
              ])
                SizedBox(
                  width: width,
                  child: TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      labelText: label,
                      hintText: 'YYYY-MM-DD',
                    ),
                    keyboardType: TextInputType.datetime,
                    onSubmitted: (_) => _apply(),
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 12),
      Text(
        context.tr(
          "Status and priority apply to tasks. Dates include deadlines and scheduled activity; undated content is excluded when a date is set.",
        ),
      ),
      const SizedBox(height: 8),
      Text(
        context.tr(
          "Times use your profile time zone. Recurring meetings and habits use their schedule dates.",
        ),
      ),
      if (_error ?? widget.query.error case final error?) ...[
        const SizedBox(height: 8),
        AppErrorBanner(message: error),
      ],
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: _apply,
            icon: const Icon(Icons.search),
            label: Text(context.tr("Apply filters")),
          ),
          TextButton(
            onPressed: widget.onClear,
            child: Text(context.tr("Clear filters")),
          ),
        ],
      ),
    ],
  );
}
