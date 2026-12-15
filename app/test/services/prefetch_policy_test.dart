import 'package:attendance_manager/services/prefetch_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('prefetchKey', () {
    test('selectByDate は年・月・日で決まる（時刻は含めない）', () {
      expect(
          prefetchKey('selectByDate', {
            'fileName': '2026年',
            'sheetName': '12月',
            'dateTime': '2026/12/16 09:30:45',
          }),
          'selectByDate|2026年|12月|2026/12/16');
    });

    test('同じ日なら時刻が違っても同じ鍵になる', () {
      final String? a = prefetchKey('selectByDate', {
        'fileName': '2026年',
        'sheetName': '12月',
        'dateTime': '2026/12/16 00:00:00',
      });
      final String? b = prefetchKey('selectByDate', {
        'fileName': '2026年',
        'sheetName': '12月',
        'dateTime': '2026/12/16 23:59:59',
      });
      expect(a, b);
    });

    test('別の日・別の月は別の鍵になる', () {
      final String? today = prefetchKey('selectByDate', {
        'fileName': '2026年',
        'sheetName': '12月',
        'dateTime': '2026/12/16 09:00:00',
      });
      final String? other = prefetchKey('selectByDate', {
        'fileName': '2026年',
        'sheetName': '12月',
        'dateTime': '2026/12/15 09:00:00',
      });
      expect(today, isNot(other));
    });

    test('先読みの対象でない操作や、足りない値では null', () {
      expect(prefetchKey('insertRows', {'fileName': '2026年'}), isNull);
      expect(prefetchKey('selectByDate', 'not a map'), isNull);
      expect(prefetchKey('selectByDate', {'fileName': '2026年'}), isNull);
      expect(
          prefetchKey('selectByDate', {
            'fileName': '2026年',
            'sheetName': '12月',
            'dateTime': 'short',
          }),
          isNull);
    });
  });

  group('isPrefetchFresh', () {
    test('60秒以内なら新しい', () {
      expect(isPrefetchFresh(startedAtMs: 1000, nowMs: 1000), isTrue);
      expect(isPrefetchFresh(startedAtMs: 1000, nowMs: 61000), isTrue);
    });

    test('60秒より古ければ捨てる', () {
      expect(isPrefetchFresh(startedAtMs: 1000, nowMs: 61001), isFalse);
    });

    test('時計が戻っていたら使わない', () {
      expect(isPrefetchFresh(startedAtMs: 5000, nowMs: 1000), isFalse);
    });
  });
}
