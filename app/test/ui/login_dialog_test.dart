import 'dart:convert';

import 'package:attendance_manager/services/attendance_service.dart';
import 'package:attendance_manager/services/device_session.dart';
import 'package:attendance_manager/services/gas_client.dart';
import 'package:attendance_manager/ui/components/dialogs/login_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late List<Map<String, dynamic>> sent;
  late AttendanceService service;
  Object? result;

  setUp(() {
    sent = [];
    result = 'not closed';
    final http.Client client = MockClient((http.Request request) async {
      final Map<String, dynamic> body =
          json.decode(request.body) as Map<String, dynamic>;
      sent.add(body);
      return http.Response(
          json.encode({
            'ok': true,
            'result': {'token': 'session-token'}
          }),
          200,
          headers: {'content-type': 'application/json'});
    });
    service = AttendanceService(
        GasClient('https://example.test/api', DeviceSession(), httpClient: client));
  });

  Future<void> openDialog(WidgetTester tester,
      {List<String>? userNames, String selectedName = '山田'}) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showDialog<Object?>(
                  context: context,
                  builder: (_) => LoginDialog(
                    selectedName: selectedName,
                    userNames: userNames,
                    attendanceService: service,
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

  testWidgets('名前の一覧を渡すと、ドロップダウンで選んだ名前でログインし、その名前を返す',
      (WidgetTester tester) async {
    await openDialog(tester, userNames: ['山田', '佐藤', '田中']);

    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('佐藤').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text('決定'));
    await tester.pumpAndSettle();

    expect(sent.single['action'], 'login');
    expect(sent.single['name'], '佐藤');
    expect(sent.single['password'], 'secret');
    expect(result, '佐藤');
  });

  testWidgets('最初に選ばれているのは、渡した名前', (WidgetTester tester) async {
    await openDialog(tester,
        userNames: ['山田', '佐藤', '田中'], selectedName: '田中');

    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text('決定'));
    await tester.pumpAndSettle();

    expect(sent.single['name'], '田中');
    expect(result, '田中');
  });

  testWidgets('渡した名前が一覧に無ければ、先頭を選ぶ', (WidgetTester tester) async {
    await openDialog(tester, userNames: ['山田', '佐藤'], selectedName: '消えた人');

    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text('決定'));
    await tester.pumpAndSettle();

    expect(sent.single['name'], '山田');
  });

  testWidgets('名前の一覧が無ければ従来どおり名前を固定して表示し、true を返す',
      (WidgetTester tester) async {
    await openDialog(tester, selectedName: '山田');

    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.text('山田'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text('決定'));
    await tester.pumpAndSettle();

    expect(sent.single['name'], '山田');
    expect(result, true);
  });
}
