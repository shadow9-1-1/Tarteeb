import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/holiday_service.dart';

final holidayServiceProvider = Provider<HolidayService>(
  (ref) => throw StateError('Holiday service must be supplied at composition'),
);

/// Country/year isolation and automatic disposal prevent old requests from
/// replacing the currently selected query. Task providers never watch this.
final holidaysProvider = FutureProvider.autoDispose
    .family<HolidayResult, HolidayQuery>(
      (ref, query) => ref.watch(holidayServiceProvider).load(query),
    );
