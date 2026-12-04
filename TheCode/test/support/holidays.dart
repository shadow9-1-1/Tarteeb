import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, Object?> holidayJson({
  String country = 'US',
  String date = '2026-01-01',
  String name = 'New Year',
  bool national = true,
  List<String>? subdivisions,
  List<String> types = const ['Public'],
}) => {
  'date': date,
  'name': name,
  'countryCode': country,
  'nationalHoliday': national,
  'subdivisionCodes': subdivisions,
  'holidayTypes': types,
};

http.Response holidayResponse([List<Map<String, Object?>>? holidays]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(holidays ?? [holidayJson()])),
      200,
    );

class TrackingHolidayClient extends MockClient {
  TrackingHolidayClient(super.handler);
  bool closed = false;
  @override
  void close() {
    closed = true;
    super.close();
  }
}
