import 'package:attendance_manager/models/attend_data.dart';
import 'package:attendance_manager/models/personal_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('personalViewName', () {
    test('個人端末は端末の持ち主の画面', () {
      expect(personalViewName(deviceUser: '山田'), '山田');
    });

    test('共有端末でログイン済みなら、ログインした人の画面', () {
      expect(personalViewName(loggedInName: '佐藤'), '佐藤');
    });

    test('共有端末で未ログインなら全員の画面', () {
      expect(personalViewName(), isNull);
    });

    test('個人端末では、ログイン情報より端末の持ち主を優先する', () {
      expect(personalViewName(deviceUser: '山田', loggedInName: '佐藤'), '山田');
    });

    test('個人端末でログアウトすると全員の画面になる', () {
      expect(personalViewName(deviceUser: '山田', loggedOut: true), isNull);
    });

    test('個人端末でログアウトしたあと別の人がログインすると、その人の画面', () {
      expect(
          personalViewName(
              deviceUser: '山田', loggedOut: true, loggedInName: '佐藤'),
          '佐藤');
    });

    test('名前固定の画面（タイムカードから開く）は対象外', () {
      expect(personalViewName(deviceUser: '山田', fixedName: '佐藤'), isNull);
      expect(personalViewName(loggedInName: '佐藤', fixedName: '佐藤'), isNull);
    });
  });

  group('canPunch', () {
    test('共有端末は、全員の画面でも打刻できる', () {
      expect(canPunch(deviceUser: null, viewName: null), isTrue);
      expect(canPunch(deviceUser: null, viewName: '佐藤'), isTrue);
    });

    test('個人端末は、自分の画面のときだけ打刻できる', () {
      expect(canPunch(deviceUser: '山田', viewName: '山田'), isTrue);
      expect(canPunch(deviceUser: '山田', viewName: '佐藤'), isTrue);
      expect(canPunch(deviceUser: '山田', viewName: null), isFalse);
    });
  });

  group('canShowLoginButton', () {
    test('個人端末でログアウト中（全員の画面）だけ出す', () {
      expect(canShowLoginButton(deviceUser: '山田', viewName: null), isTrue);
    });

    test('自分の画面や共有端末では出さない', () {
      expect(canShowLoginButton(deviceUser: '山田', viewName: '山田'), isFalse);
      expect(canShowLoginButton(deviceUser: null, viewName: null), isFalse);
      expect(canShowLoginButton(deviceUser: null, viewName: '佐藤'), isFalse);
    });
  });

  group('filterByName', () {
    final List<AttendData> data = [
      AttendData('山田', AttendType.clockIn, DateTime(2026, 12, 15, 9)),
      AttendData('佐藤', AttendType.clockIn, DateTime(2026, 12, 15, 9, 5)),
      AttendData('山田', AttendType.clockOut, DateTime(2026, 12, 15, 18)),
    ];

    test('名前が null なら全員分', () {
      expect(filterByName(data, null), data);
    });

    test('名前を指定すると本人の分だけ', () {
      final List<AttendData> result = filterByName(data, '山田');
      expect(result.map((AttendData d) => d.type),
          [AttendType.clockIn, AttendType.clockOut]);
      expect(result.every((AttendData d) => d.name == '山田'), isTrue);
    });

    test('該当者がいなければ空', () {
      expect(filterByName(data, '田中'), isEmpty);
    });
  });
}
