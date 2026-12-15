import 'package:attendance_manager/models/attend_data.dart';
import 'package:attendance_manager/models/timecard_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// 2026-08-31 は月曜日、2026-08-29 は土曜日。
AttendData _in(DateTime t, {List<String>? remarks}) =>
    AttendData('山田', AttendType.clockIn, t, remarks: remarks);
AttendData _out(DateTime t) => AttendData('山田', AttendType.clockOut, t);

TimecardData _create(List<AttendData> list) => TimecardData.create(list).single;

void main() {
  // TimecardData は日本語の DateFormat を作るので、ロケールデータが要る。
  setUpAll(() => initializeDateFormatting('ja'));

  group('昼休憩の差し引き', () {
    test('平日に午前から出勤して午後に退勤すると1時間引き、備考に出す', () {
      final TimecardData data = _create([
        _in(DateTime(2026, 8, 31, 9, 0)),
        _out(DateTime(2026, 8, 31, 18, 0)),
      ]);

      expect(data.lunchBreakDeducted, true);
      expect(data.elapsedTime, 8.0);
      expect(data.remarksStr, '昼休憩 -1h');
    });

    test('「昼休憩なし」の印があれば引かず、備考に印を出す', () {
      final TimecardData data = _create([
        _in(DateTime(2026, 8, 31, 9, 0), remarks: ['昼休憩なし']),
        _out(DateTime(2026, 8, 31, 18, 0)),
      ]);

      expect(data.lunchBreakSkipped, true);
      expect(data.lunchBreakDeducted, false);
      expect(data.elapsedTime, 9.0);
      expect(data.remarksStr, '昼休憩なし');
    });

    test('土曜は引かず、備考にも出さない', () {
      final TimecardData data = _create([
        _in(DateTime(2026, 8, 29, 9, 0)),
        _out(DateTime(2026, 8, 29, 18, 0)),
      ]);

      expect(data.lunchBreakDeducted, false);
      expect(data.elapsedTime, 9.0);
      expect(data.remarksStr, '');
    });

    test('14時より前に退勤した日は引かず、備考にも出さない', () {
      final TimecardData data = _create([
        _in(DateTime(2026, 8, 31, 9, 0)),
        _out(DateTime(2026, 8, 31, 12, 0)),
      ]);

      expect(data.lunchBreakDeducted, false);
      expect(data.elapsedTime, 3.0);
      expect(data.remarksStr, '');
    });

    test('条件を満たさない日に印があっても、備考には出さない', () {
      final TimecardData data = _create([
        _in(DateTime(2026, 8, 29, 9, 0), remarks: ['昼休憩なし']),
        _out(DateTime(2026, 8, 29, 18, 0)),
      ]);

      expect(data.lunchBreakSkipped, true);
      expect(data.remarksStr, '');
    });

    test('他の備考は残し、空文字は出さない', () {
      final TimecardData data = TimecardData('山田',
          clockInTime: DateTime(2026, 8, 31, 9, 0),
          clockOutTime: DateTime(2026, 8, 31, 18, 0),
          remarks: ['', 'メモ']);

      expect(data.remarksStr, 'メモ, 昼休憩 -1h');
    });

    test('退勤がない（エラー）の組は、差し引きも備考もない', () {
      final TimecardData data = _create([
        _in(DateTime(2026, 8, 31, 9, 0)),
      ]);

      expect(data.lunchBreakDeducted, false);
      expect(data.elapsedTime, 0);
      expect(data.remarksStr, '退勤エラー');
    });
  });
}
