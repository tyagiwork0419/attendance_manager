import 'package:attendance_manager/models/attend_data.dart';
import 'package:attendance_manager/models/punch_sequence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime day = DateTime(2026, 11, 29);
  DateTime at(int h) => DateTime(day.year, day.month, day.day, h);

  test('同じ種類が隣り合うと理由を返す', () {
    final String? result = PunchSequence.findConflict(
      dataList: [AttendData('山田', AttendType.clockIn, at(9))],
      name: '山田',
      type: AttendType.clockIn,
      dateTime: at(10),
    );
    expect(result, isNotNull);
    expect(result, contains('09:00'));
    expect(result, contains('退勤'));
  });

  test('交互に並ぶなら null', () {
    final String? result = PunchSequence.findConflict(
      dataList: [AttendData('山田', AttendType.clockIn, at(9))],
      name: '山田',
      type: AttendType.clockOut,
      dateTime: at(18),
    );
    expect(result, isNull);
  });

  test('他人のデータは無視する', () {
    final String? result = PunchSequence.findConflict(
      dataList: [AttendData('佐藤', AttendType.clockIn, at(9))],
      name: '山田',
      type: AttendType.clockIn,
      dateTime: at(10),
    );
    expect(result, isNull);
  });

  test('有休は対象外', () {
    final String? result = PunchSequence.findConflict(
      dataList: [AttendData('山田', AttendType.clockIn, at(9))],
      name: '山田',
      type: AttendType.paidHoliday,
      dateTime: at(10),
    );
    expect(result, isNull);
  });
}
