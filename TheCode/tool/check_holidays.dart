import 'dart:io';

import 'package:tarteeb/features/shared/holidays/data/nager_holiday_service.dart';
import 'package:tarteeb/features/shared/holidays/domain/holiday_service.dart';

/// Opt-in live smoke check using the actual application adapter, not a fixture.
Future<void> main(List<String> args) async {
  final query = HolidayQuery(
    args.isEmpty ? 'US' : args[0],
    args.length < 2 ? 2026 : int.parse(args[1]),
  );
  final result = await NagerHolidayService().load(query);
  stdout.writeln(
    '${query.countryCode}/${query.year}: ${result.source.name}; '
    '${result.holidays.length} public holidays',
  );
  for (final holiday in result.holidays.take(3)) {
    stdout.writeln('${holiday.date} ${holiday.name}');
  }
  if (result.source != HolidaySource.provider) exitCode = 1;
}
