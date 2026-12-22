import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/state/app_clock.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/presentation/task_navigation.dart';
import '../application/holiday_providers.dart';
import '../domain/holiday_service.dart';

class PublicHolidaysPanel extends ConsumerStatefulWidget {
  const PublicHolidaysPanel({required this.mode, super.key});
  final TaskMode mode;

  @override
  ConsumerState<PublicHolidaysPanel> createState() =>
      _PublicHolidaysPanelState();
}

class _PublicHolidaysPanelState extends ConsumerState<PublicHolidaysPanel> {
  final _form = GlobalKey<FormState>();
  final _country = TextEditingController();
  late final _year = TextEditingController(
    text: '${ref.read(appClockProvider)().year.clamp(1900, 2100)}',
  );
  HolidayQuery? _query;

  @override
  void dispose() {
    _country.dispose();
    _year.dispose();
    super.dispose();
  }

  void _load() {
    if (!_form.currentState!.validate()) return;
    final query = HolidayQuery(_country.text, int.parse(_year.text.trim()));
    if (_query == query) {
      if (ref.read(holidaysProvider(query)).isLoading) return;
      ref.invalidate(holidaysProvider(query));
    }
    setState(() => _query = query);
  }

  @override
  Widget build(BuildContext context) {
    final query = _query;
    final state = query == null ? null : ref.watch(holidaysProvider(query));
    return Card(
      child: ExpansionTile(
        // Keep the tile's boolean state separate from the calendar scroll
        // offset, and the text fields' offsets separate from the tile state.
        key: PageStorageKey('holidays-${widget.mode.name}'),
        title: Text(context.tr("Public holidays")),
        subtitle: Text(context.tr("Choose a country and year")),
        childrenPadding: const EdgeInsets.all(16),
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const PageStorageKey('holiday-country'),
                  controller: _country,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: context.tr("Country code"),
                    helperText: context.tr(
                      "Two letters, e.g. EG (Egypt), US or GB.",
                    ),
                    helperMaxLines: 3,
                    errorMaxLines: 3,
                  ),
                  validator: (value) => context.validation(
                    HolidayQuery.countryError(value ?? ''),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const PageStorageKey('holiday-year'),
                  controller: _year,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: context.tr("Holiday year"),
                    helperText: '1900–2100',
                    errorMaxLines: 3,
                  ),
                  validator: (value) =>
                      context.validation(HolidayQuery.yearError(value ?? '')),
                  onFieldSubmitted: (_) => _load(),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: _load,
                      child: Text(context.tr("Show holidays")),
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          context.go(TaskNavigation.create(widget.mode)),
                      child: Text(context.tr("Create task")),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (query != null) ...[
            const SizedBox(height: 16),
            Text(
              context.tr("Public holidays · {0} · {1}", [
                query.countryCode,
                query.year,
              ]),
            ),
            state!.when(
              skipLoadingOnRefresh: false,
              loading: () => Semantics(
                liveRegion: true,
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    context.tr("Loading holidays… You can still create tasks."),
                  ),
                ),
              ),
              error: (_, _) => _unavailable(),
              data: _result,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            context.tr(
              "Source: Nager.Date. Coverage varies by country; regional holidays apply only to the listed subdivisions.",
            ),
          ),
        ],
      ),
    );
  }

  Widget _unavailable() => Column(
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          context.tr(
            "Holidays unavailable for this country/year. No saved dates are available. Check the country code or try again. You can still create tasks.",
          ),
        ),
      ),
      TextButton(onPressed: _retry, child: Text(context.tr("Retry holidays"))),
    ],
  );

  void _retry() => ref.invalidate(holidaysProvider(_query!));

  Widget _result(HolidayResult result) {
    if (result.source == HolidaySource.unavailable) return _unavailable();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            result.source == HolidaySource.cached
                ? context.tr(
                    "Holiday service unavailable. Showing saved dates from {0} (UTC); they may be out of date. You can still create tasks.",
                    [result.fetchedAt!.toIso8601String()],
                  )
                : context.tr("Provider dates retrieved {0} (UTC).", [
                    result.fetchedAt!.toIso8601String(),
                  ]),
          ),
        ),
        if (result.source == HolidaySource.cached)
          TextButton(
            onPressed: _retry,
            child: Text(context.tr("Retry holidays")),
          ),
        if (result.holidays.isEmpty)
          Text(
            context.tr(
              "The provider returned no public holidays for this selection.",
            ),
          ),
        for (final holiday in result.holidays)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              '${context.displayDate(holiday.date)} — ${holiday.name}\n'
              '${holiday.national ? context.tr("Nationwide") : context.tr("Regional: {0}", [holiday.subdivisions.join(', ')])}',
            ),
          ),
      ],
    );
  }
}
