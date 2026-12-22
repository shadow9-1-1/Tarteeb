import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/app_clock.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/settings/application/account_settings_view_model.dart';

final _zoneProvider = Provider.autoDispose<String?>((ref) {
  final settings = ref.watch(accountSettingsStateProvider).asData?.value;
  final persistent = ref.watch(accountSettingsRepositoryProvider) != null;
  if (persistent && settings?.ready != true) return null;
  return settings?.ready == true ? settings!.settings.timeZone : 'UTC';
});

/// Derive the profile day without reloading documents on every clock tick.
/// Reading the clock directly also covers saves between midnight and the next tick.
final personalTodayProvider = Provider.autoDispose<String?>((ref) {
  ref.watch(appNowProvider);
  final zone = ref.watch(_zoneProvider);
  return _day(zone, ref.watch(appClockProvider)());
});

String? currentPersonalDay(WidgetRef ref) =>
    _day(ref.read(_zoneProvider), ref.read(appClockProvider)());

String? _day(String? zone, DateTime now) {
  if (zone == null) return null;
  return CalendarCalculator.local(now, zone).toIso8601String().substring(0, 10);
}
