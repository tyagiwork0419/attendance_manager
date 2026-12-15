import 'package:attendance_manager/application/constants.dart';
import 'package:attendance_manager/services/attendance_service.dart';
import 'package:attendance_manager/services/device_session.dart';
import 'package:attendance_manager/services/gas_client.dart';
import 'package:attendance_manager/ui/components/command_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AttendanceService service;

  setUp(() {
    service = AttendanceService(
        GasClient('https://example.test/api', DeviceSession()));
  });

  Future<void> show(WidgetTester tester, {bool? enabled, bool timecard = true}) {
    return tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: enabled == null
              ? CommandButtons(service, '山田', DateTime(2026, 12, 16, 9),
                  dataList: const [], timecard: timecard)
              : CommandButtons(service, '山田', DateTime(2026, 12, 16, 9),
                  dataList: const [], timecard: timecard, enabled: enabled),
        ),
      ),
    ));
  }

  /// 画面に出ているボタンの onPressed。無効なら null。
  Map<String, VoidCallback?> pressHandlers(WidgetTester tester) {
    final Map<String, VoidCallback?> result = {};
    for (final String label in ['出勤', '退勤', '有休', 'タイムカード']) {
      final Finder button =
          find.ancestor(of: find.text(label), matching: find.byType(ElevatedButton));
      if (button.evaluate().isEmpty) {
        continue;
      }
      result[label] = tester.widget<ElevatedButton>(button).onPressed;
    }
    return result;
  }

  testWidgets('既定では、すべてのボタンが押せる', (tester) async {
    await show(tester);

    final Map<String, VoidCallback?> handlers = pressHandlers(tester);
    expect(handlers.keys, ['出勤', '退勤', '有休', 'タイムカード']);
    expect(handlers.values.every((VoidCallback? h) => h != null), isTrue);
  });

  testWidgets('enabled: false なら、すべてのボタンが押せない（表示は残る）', (tester) async {
    await show(tester, enabled: false);

    final Map<String, VoidCallback?> handlers = pressHandlers(tester);
    expect(handlers.keys, ['出勤', '退勤', '有休', 'タイムカード']);
    expect(handlers.values.every((VoidCallback? h) => h == null), isTrue);
  });

  testWidgets('enabled を false から true に戻すと、また押せる', (tester) async {
    await show(tester, enabled: false);
    expect(pressHandlers(tester).values.every((VoidCallback? h) => h == null),
        isTrue);

    await show(tester, enabled: true);
    expect(pressHandlers(tester).values.every((VoidCallback? h) => h != null),
        isTrue);
  });

  testWidgets('無効のボタンは灰色に見え、有効のボタンは元の色のまま', (tester) async {
    Color? background(WidgetTester t, String label, Set<MaterialState> states) {
      final Finder button = find.ancestor(
          of: find.text(label), matching: find.byType(ElevatedButton));
      return t
          .widget<ElevatedButton>(button)
          .style!
          .backgroundColor!
          .resolve(states);
    }

    Color? textColor(WidgetTester t, String label) =>
        t.widget<Text>(find.text(label)).style?.color;

    await show(tester, enabled: true);
    expect(background(tester, '出勤', {}), Constants.green);
    expect(background(tester, '退勤', {}), Constants.red);
    expect(textColor(tester, '出勤'), Colors.black);

    await show(tester, enabled: false);
    for (final String label in ['出勤', '退勤', '有休', 'タイムカード']) {
      expect(background(tester, label, {MaterialState.disabled}),
          isNot(background(tester, label, {})),
          reason: '$label は無効のとき、有効の色のままにしない');
      expect(textColor(tester, label), isNot(Colors.black),
          reason: '$label の文字も無効の色にする');
    }
  });

  testWidgets('出し分けは変わらない（timecard: false ならタイムカードは出ない）', (tester) async {
    await show(tester, enabled: false, timecard: false);

    expect(pressHandlers(tester).keys, ['出勤', '退勤', '有休']);
  });
}
