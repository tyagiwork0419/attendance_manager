import 'dart:convert';

import 'package:attendance_manager/services/attendance_service.dart';
import 'package:attendance_manager/services/device_session.dart';
import 'package:attendance_manager/services/gas_client.dart';
import 'package:attendance_manager/ui/components/dialogs/personal_device_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late List<Map<String, dynamic>> sent;
  late AttendanceService service;
  late DeviceSession device;
  late Map<String, dynamic> response;
  bool? result;

  setUp(() {
    sent = [];
    result = null;
    response = {
      'ok': true,
      'result': {'user': '佐藤', 'shared': false}
    };
    device = DeviceSession()..save('device-token', null);
    final http.Client client = MockClient((http.Request request) async {
      sent.add(json.decode(request.body) as Map<String, dynamic>);
      return http.Response.bytes(utf8.encode(json.encode(response)), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    service = AttendanceService(
        GasClient('https://example.test/api', device, httpClient: client));
  });

  Future<void> openDialog(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showDialog<bool>(
                  context: context,
                  builder: (_) => PersonalDeviceDialog(
                    attendanceService: service,
                    userNames: const ['山田', '佐藤', '田中'],
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('名前を選んでパスワードを入れると、その人の個人端末になる',
      (WidgetTester tester) async {
    await openDialog(tester);

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('佐藤').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text('個人端末にする').last);
    await tester.pumpAndSettle();

    expect(sent.single['action'], 'updateDeviceOwner');
    expect(sent.single['name'], '佐藤');
    expect(sent.single['password'], 'secret');
    expect(sent.single['shared'], false);
    expect(device.user, '佐藤');
    expect(result, true);
  });

  testWidgets('パスワードが違うとエラーを出して閉じない', (WidgetTester tester) async {
    response = {
      'ok': false,
      'error': '名前またはパスワードが違います',
      'code': 'invalid_credentials'
    };
    await openDialog(tester);

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.text('個人端末にする').last);
    await tester.pumpAndSettle();

    expect(find.text('パスワードが違います'), findsOneWidget);
    expect(result, isNull);
    expect(device.user, isNull);
  });
}
