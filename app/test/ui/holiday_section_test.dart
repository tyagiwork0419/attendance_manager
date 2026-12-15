import 'dart:convert';

import 'package:attendance_manager/services/attendance_service.dart';
import 'package:attendance_manager/services/device_session.dart';
import 'package:attendance_manager/services/gas_client.dart';
import 'package:attendance_manager/ui/components/holiday_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  late List<Map<String, dynamic>> sent;
  late List<Map<String, String>> holidays;
  late AttendanceService service;

  setUpAll(() => initializeDateFormatting('ja'));

  setUp(() {
    sent = [];
    holidays = [
      {'date': '2026/01/01', 'name': '元日', 'kind': 'national'},
      {'date': '2026/08/13', 'name': 'お盆', 'kind': 'company'},
    ];
    final DeviceSession device = DeviceSession()..save('device-token', '八木');
    final http.Client client = MockClient((http.Request request) async {
      final Map<String, dynamic> body =
          json.decode(request.body) as Map<String, dynamic>;
      sent.add(body);
      dynamic result;
      switch (body['action']) {
        case 'getHolidayList':
          result = holidays;
          break;
        case 'listYears':
          result = json.encode([2025, 2026]);
          break;
        case 'deleteHoliday':
          holidays.removeWhere((h) => h['date'] == body['date']);
          result = {'removed': true};
          break;
        case 'addCompanyHolidays':
          result = {'added': 3};
          break;
        case 'importNationalHolidays':
          result = {'added': 1};
          break;
        default:
          result = {};
      }
      return http.Response.bytes(
          utf8.encode(json.encode({'ok': true, 'result': result})), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    service = AttendanceService(
        GasClient('https://example.test/api', device, httpClient: client));
  });

  Future<void> open(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: HolidaySection(
                    attendanceService: service,
                    initialYear: 2026,
                    years: const [2025, 2026, 2027])))));
    await tester.pumpAndSettle();
  }

  testWidgets('その年の休日の一覧を、祝日と会社の休日の区別つきで表示する', (WidgetTester tester) async {
    await open(tester);

    expect(sent.first['action'], 'getHolidayList');
    expect(sent.first['year'], 2026);
    expect(find.text('元日'), findsOneWidget);
    expect(find.text('お盆'), findsOneWidget);
    expect(find.text('祝日'), findsOneWidget);
    expect(find.text('会社'), findsOneWidget);
  });

  testWidgets('削除ボタンで休日を消して、一覧を取り直す', (WidgetTester tester) async {
    await open(tester);

    await tester.tap(find.byTooltip('お盆を削除'));
    await tester.pumpAndSettle();

    final Map<String, dynamic> del =
        sent.firstWhere((m) => m['action'] == 'deleteHoliday');
    expect(del['date'], '2026/08/13');
    expect(del['kind'], 'company');
    expect(find.text('お盆'), findsNothing);
  });

  testWidgets('名前が空のままでは追加できず、通信しない', (WidgetTester tester) async {
    await open(tester);

    await tester.tap(find.text('休日に追加'));
    await tester.pumpAndSettle();

    expect(sent.where((m) => m['action'] == 'addCompanyHolidays'), isEmpty);
    expect(find.text('名前を入力してください'), findsOneWidget);
  });

  testWidgets('祝日の取り込み直しは、その年を送る', (WidgetTester tester) async {
    await open(tester);

    await tester.tap(find.text('この年の祝日を取り込み直す'));
    await tester.pumpAndSettle();

    final Map<String, dynamic> imp =
        sent.firstWhere((m) => m['action'] == 'importNationalHolidays');
    expect(imp['year'], 2026);
  });
}
