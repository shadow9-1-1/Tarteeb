import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../domain/productivity_summary.dart';

class SummaryRangeForm extends StatefulWidget {
  const SummaryRangeForm({
    required this.range,
    required this.onApply,
    super.key,
  });
  final SummaryRange range;
  final ValueChanged<SummaryRange> onApply;
  @override
  State<SummaryRangeForm> createState() => _SummaryRangeFormState();
}

class _SummaryRangeFormState extends State<SummaryRangeForm> {
  late final _from = TextEditingController(text: widget.range.from);
  late final _until = TextEditingController(text: widget.range.until);
  String? _error;
  @override
  void dispose() {
    _from.dispose();
    _until.dispose();
    super.dispose();
  }

  void _apply() {
    final range = SummaryRange(_from.text.trim(), _until.text.trim());
    setState(() => _error = range.error);
    if (_error == null) {
      FocusScope.of(context).unfocus();
      widget.onApply(range);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (label, controller) in [
            (context.tr("From date"), _from),
            (context.tr("Through date"), _until),
          ])
            SizedBox(
              width: 240,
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
      ),
      if (_error ?? widget.range.error case final error?) ...[
        const SizedBox(height: 12),
        AppErrorBanner(message: error),
      ],
      const SizedBox(height: 12),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton(
          onPressed: _apply,
          child: Text(context.tr("Show summary")),
        ),
      ),
    ],
  );
}
