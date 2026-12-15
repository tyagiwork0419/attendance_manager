import 'dart:convert';

import 'package:attendance_manager/models/attend_data.dart';
import 'package:attendance_manager/services/attendance_service.dart';
import 'package:attendance_manager/services/device_session.dart';
import 'package:attendance_manager/services/gas_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _row(int id, String name, String type, String dateTime) =>
    {
      'id': id,
      'name': name,
      'type': type,
      'dateTime': dateTime,
      'status': 'normal',
      'remarks': '',
    };

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
    utf8.encode(json.encode(body)), status,
    headers: {'content-type': 'application/json; charset=utf-8'});

/// 送られたリクエストを記録し、[handler] の結果を `{ok: true, result: ...}` で返す。
class _Fixture {
  final List<Map<String, dynamic>> sent = [];
  late final AttendanceService service;
  late final DeviceSession session;

  _Fixture(dynamic Function(Map<String, dynamic> request) handler,
      {bool registered = true}) {
    session = DeviceSession();
    if (registered) {
      session.save('device-token', '山田');
    }
    final http.Client client = MockClient((http.Request request) async {
      final Map<String, dynamic> body =
          json.decode(request.body) as Map<String, dynamic>;
      sent.add(body);
      return _json({'ok': true, 'result': handler(body)});
    });
    service = AttendanceService(
        GasClient('https://example.test/api', session, httpClient: client));
  }
}

void main() {
  test('日付の取得は selectByDate を呼び、行を AttendData にする', () async {
    final _Fixture f = _Fixture((_) => [
          _row(1, '山田', '出勤', '2026/11/29 09:00:00'),
        ]);

    final List<AttendData> result = await f.service
        .getByDateTime('2026年', '11月', DateTime(2026, 11, 29, 12));

    expect(result.single.name, '山田');
    expect(result.single.type, AttendType.clockIn);
    expect(f.sent.single['action'], 'selectByDate');
    expect(f.sent.single['deviceToken'], 'device-token');
    expect(f.sent.single['parameters']['dateTime'], '2026/11/29 12:00:00');
  });

  test('名前での取得は時刻順に並べ直す', () async {
    final _Fixture f = _Fixture((_) => [
          _row(2, '山田', '退勤', '2026/11/29 18:00:00'),
          _row(1, '山田', '出勤', '2026/11/29 09:00:00'),
        ]);

    final List<AttendData> result =
        await f.service.getByName('2026年', '11月', '山田');

    expect(result.map((AttendData d) => d.id), [1, 2]);
  });

  test('年一覧は昇順で返し、2回目以降は通信しない', () async {
    final _Fixture f = _Fixture((_) => [2026, 2024, 2025]);

    expect(await f.service.getAvailableYears(), [2024, 2025, 2026]);
    expect(await f.service.getAvailableYears(), [2024, 2025, 2026]);

    expect(f.sent.length, 1);
  });

  test('設定を読み込むと標準労働時間に反映される', () async {
    final _Fixture f =
        _Fixture((_) => {'standardWorkHoursPerDay': 7.5});

    await f.service.primeSettings();

    expect(f.service.standardWorkHoursPerDay, 7.5);
  });

  test('招待情報の取得は管理者の認証情報と対象者名を送る', () async {
    final _Fixture f =
        _Fixture((_) => {'user': '大滝', 'password': '222222'});

    final Map<String, dynamic> result =
        await f.service.getInviteCredentials('八木', '111111', '大滝');

    expect(result['user'], '大滝');
    expect(result['password'], '222222');
    expect(f.sent.single['action'], 'getInviteCredentials');
    expect(f.sent.single['name'], '八木');
    expect(f.sent.single['password'], '111111');
    expect(f.sent.single['target'], '大滝');
    expect(f.sent.single['deviceToken'], 'device-token');
  });

  test('共有端末の権限の一覧は管理者の認証情報を送る', () async {
    final _Fixture f = _Fixture((_) => [
          {'name': '八木', 'isAdmin': true, 'canShare': false},
          {'name': '大滝', 'isAdmin': false, 'canShare': true},
        ]);

    final List<Map<String, dynamic>> result =
        await f.service.getSharedDevicePermissions('八木', '111111');

    expect(result.length, 2);
    expect(result[1]['name'], '大滝');
    expect(result[1]['canShare'], true);
    expect(f.sent.single['action'], 'getSharedDevicePermissions');
    expect(f.sent.single['name'], '八木');
    expect(f.sent.single['password'], '111111');
    expect(f.sent.single['deviceToken'], 'device-token');
  });

  test('共有端末の権限の付与は対象者と allowed を送る', () async {
    final _Fixture f =
        _Fixture((_) => {'name': '大滝', 'canShare': true});

    await f.service.setSharedDevicePermission('八木', '111111', '大滝', true);

    expect(f.sent.single['action'], 'setSharedDevicePermission');
    expect(f.sent.single['target'], '大滝');
    expect(f.sent.single['allowed'], true);
    expect(f.sent.single['name'], '八木');
  });

  test('ログインに成功すると、サーバーが返した管理者かどうかを覚え、解除すると戻す', () async {
    bool isAdmin = true;
    final _Fixture f = _Fixture(
        (_) => {'token': 'session-token', 'name': '八木', 'isAdmin': isAdmin});

    expect(f.service.isSessionAdmin, false);

    expect(await f.service.login('八木', '111111'), true);
    expect(f.service.isSessionAdmin, true);

    f.service.logout();
    expect(f.service.isSessionAdmin, false);

    isAdmin = false;
    await f.service.login('大滝', '222222');
    expect(f.service.isSessionAdmin, false);
  });

  test('端末の持ち主と管理者かどうかは、端末トークンだけで取得できる', () async {
    final _Fixture f = _Fixture((_) => {'user': '八木', 'isAdmin': true});

    final Map<String, dynamic> info = await f.service.getDeviceInfo();

    expect(info['user'], '八木');
    expect(info['isAdmin'], true);
    expect(f.sent.single['action'], 'getDeviceInfo');
    expect(f.sent.single['deviceToken'], 'device-token');
  });

  test('登録解除された端末のエラーでは端末登録を破棄する', () async {
    final http.Client client = MockClient((_) async => _json({
          'ok': false,
          'error': '端末が無効です',
          'code': 'device_unauthorized',
        }));
    final DeviceSession session = DeviceSession()..save('old-token', '山田');
    final AttendanceService service = AttendanceService(
        GasClient('https://example.test/api', session, httpClient: client));

    await expectLater(
        service.getByName('2026年', '11月', '山田'),
        throwsA(isA<GasException>()
            .having((GasException e) => e.isDeviceUnauthorized, 'code', true)));

    expect(service.isDeviceRegistered, false);
  });

  test('HTTP エラーは GasException になる', () async {
    final http.Client client =
        MockClient((_) async => http.Response('oops', 500));
    final AttendanceService service = AttendanceService(GasClient(
        'https://example.test/api', DeviceSession(),
        httpClient: client));

    await expectLater(
        service.getByName('2026年', '11月', '山田'), throwsA(isA<GasException>()));
  });
}
