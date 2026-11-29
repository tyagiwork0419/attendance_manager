import 'package:attendance_manager/models/attend_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('JSON に変換して戻しても同じ内容になる', () {
    final AttendData original = AttendData(
        '山田', AttendType.clockIn, DateTime(2026, 11, 29, 9, 30, 15));

    final Map<String, dynamic> json = original.toJson();
    json['id'] = 1;
    final AttendData restored = AttendData.fromJson(json);

    expect(restored.name, '山田');
    expect(restored.type, AttendType.clockIn);
    expect(restored.dateTime, DateTime(2026, 11, 29, 9, 30, 15));
    expect(restored.status, Status.normal);
  });

  test('日時は yyyy/MM/dd HH:mm:ss 形式で送る', () {
    final AttendData data = AttendData(
        '山田', AttendType.clockOut, DateTime(2026, 1, 2, 3, 4, 5));

    expect(data.toJson()['dateTime'], '2026/01/02 03:04:05');
  });
}
