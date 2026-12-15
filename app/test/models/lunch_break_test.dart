import 'package:attendance_manager/models/lunch_break.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isLunchBreakSkipped', () {
    test('印があれば true', () {
      expect(isLunchBreakSkipped(['昼休憩なし']), true);
      expect(isLunchBreakSkipped(['メモ', '昼休憩なし']), true);
    });

    test('印がない・空・null なら false', () {
      expect(isLunchBreakSkipped(['メモ']), false);
      expect(isLunchBreakSkipped([]), false);
      expect(isLunchBreakSkipped(['']), false);
      expect(isLunchBreakSkipped(null), false);
    });
  });

  group('withLunchBreakSkipped', () {
    test('外すときは印を足す', () {
      expect(withLunchBreakSkipped([], true), ['昼休憩なし']);
    });

    test('他の備考は残す', () {
      expect(withLunchBreakSkipped(['メモ'], true), ['メモ', '昼休憩なし']);
    });

    test('すでに印があっても重複しない', () {
      expect(withLunchBreakSkipped(['昼休憩なし'], true), ['昼休憩なし']);
    });

    test('戻すときは印だけを取り除く', () {
      expect(withLunchBreakSkipped(['メモ', '昼休憩なし'], false), ['メモ']);
    });

    test('シートの空の備考（空文字だけのリスト）は空文字を取り除く', () {
      expect(withLunchBreakSkipped([''], true), ['昼休憩なし']);
      expect(withLunchBreakSkipped(['', '昼休憩なし'], false), isEmpty);
    });

    test('null は空として扱う', () {
      expect(withLunchBreakSkipped(null, true), ['昼休憩なし']);
      expect(withLunchBreakSkipped(null, false), isEmpty);
    });
  });
}
