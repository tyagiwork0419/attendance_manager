import 'dart:convert';

import 'package:attendance_manager/services/attendance_service.dart';
import 'package:attendance_manager/services/device_session.dart';
import 'package:attendance_manager/services/gas_client.dart';
import 'package:attendance_manager/ui/components/dialogs/change_password_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late List<Map<String, dynamic>> sent;
  late AttendanceService service;
  bool? result;

  setUp(() {
    sent = [];
    result = null;
    final http.Client client = MockClient((http.Request request) async {
      sent.add(json.decode(request.body) as Map<String, dynamic>);
      return http.Response.bytes(
          utf8.encode(json.encode({'ok': true, 'result': null})), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    service = AttendanceService(GasClient(
        'https://example.test/api', DeviceSession()..save('device-token', null),
        httpClient: client));
  });

  Future<void> open(WidgetTester tester,
      {List<String> names = const ['山田', '佐藤'],
      String? initialName,
      String? fixedName}) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showDialog<bool>(
                  context: context,
                  builder: (_) => ChangePasswordDialog(
                    attendanceService: service,
                    userNames: names,
                    initialName: initialName,
                    fixedName: fixedName,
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

  Future<void> fillAndSubmit(WidgetTester tester) async {
    final Finder fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'oldpass');
    await tester.enterText(fields.at(1), 'newpass1');
    await tester.enterText(fields.at(2), 'newpass1');
    await tester.tap(find.text('変更'));
    await tester.pumpAndSettle();
  }

  testWidgets('名前を固定しないときは、名前をドロップダウンで選べる', (tester) async {
    await open(tester, initialName: '佐藤');

    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);

    await fillAndSubmit(tester);
    expect(sent.single['name'], '佐藤');
  });

  testWidgets('名前を固定したときは、選ばせず、その名前を表示する', (tester) async {
    await open(tester, fixedName: '山田');

    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.text('山田'), findsOneWidget);
  });

  testWidgets('名前を固定したときは、その名前でパスワードを変更する', (tester) async {
    await open(tester, fixedName: '山田', initialName: '佐藤');

    await fillAndSubmit(tester);

    expect(sent.single['action'], 'changePassword');
    expect(sent.single['name'], '山田');
    expect(sent.single['currentPassword'], 'oldpass');
    expect(sent.single['newPassword'], 'newpass1');
    expect(result, isTrue);
  });

  testWidgets('名前の一覧がまだ無くても、名前を固定していれば変更できる', (tester) async {
    await open(tester, names: const [], fixedName: '山田');

    await fillAndSubmit(tester);

    expect(sent.single['name'], '山田');
    expect(result, isTrue);
  });
}
