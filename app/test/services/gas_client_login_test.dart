import 'dart:convert';

import 'package:attendance_manager/services/login_store.dart';
import 'package:attendance_manager/services/device_session.dart';
import 'package:attendance_manager/services/device_storage.dart';
import 'package:attendance_manager/services/gas_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Fixture {
  final List<Map<String, dynamic>> sent = [];
  final DeviceStorage storage = DeviceStorage();
  int now = 1000000;
  late final LoginStore store;
  late final GasClient client;
  late Map<String, dynamic> loginResponse;

  _Fixture() {
    store = LoginStore(storage, nowMs: () => now);
    loginResponse = {
      'ok': true,
      'result': {
        'token': 'session-token',
        'name': '八木',
        'expiresIn': 60,
        'isAdmin': true,
      }
    };
    final http.Client http_ = MockClient((http.Request request) async {
      final Map<String, dynamic> body =
          json.decode(request.body) as Map<String, dynamic>;
      sent.add(body);
      final Map<String, dynamic> response = body['action'] == 'login'
          ? loginResponse
          : {'ok': true, 'result': []};
      return http.Response.bytes(utf8.encode(json.encode(response)), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    client = GasClient(
        'https://example.test/api', DeviceSession()..save('device-token', null),
        httpClient: http_, loginStore: store, nowMs: () => now);
  }
}

void main() {
  test('ログインに成功すると、サーバーが返した期限つきで保存する', () async {
    final _Fixture f = _Fixture();

    expect(await f.client.login('八木', 'pw'), isTrue);

    final SavedLogin? saved = f.store.load();
    expect(saved?.name, '八木');
    expect(saved?.token, 'session-token');
    expect(saved?.isAdmin, isTrue);
    expect(saved?.expiresAtMs, f.now + 60 * 1000);
  });

  test('パスワードが違うときは、何も保存しない', () async {
    final _Fixture f = _Fixture();
    f.loginResponse = {
      'ok': false,
      'error': '名前またはパスワードが違います',
      'code': 'invalid_credentials',
    };

    expect(await f.client.login('八木', 'wrong'), isFalse);
    expect(f.store.load(), isNull);
  });

  test('あとからログインした人で、保存が置き換わる', () async {
    final _Fixture f = _Fixture();
    await f.client.login('八木', 'pw');

    f.loginResponse = {
      'ok': true,
      'result': {
        'token': 'second-token',
        'name': '大滝',
        'expiresIn': 60,
        'isAdmin': false,
      }
    };
    await f.client.login('大滝', 'pw');

    expect(f.store.load()?.token, 'second-token');
  });

  test('restoreLogin は、保存した名前・管理者・トークンを戻す', () async {
    final _Fixture f = _Fixture();
    f.store.save(SavedLogin(
        name: '大滝',
        token: 'saved-token',
        isAdmin: true,
        expiresAtMs: f.now + 1000));

    expect(f.client.isAuthenticated, isFalse);
    expect(f.client.restoreLogin(), '大滝');

    expect(f.client.isAuthenticated, isTrue);
    expect(f.client.isSessionAdmin, isTrue);

    // 以後の要求には、戻したトークンが付く。
    await f.client.getUserNames();
    expect(f.sent.single['token'], 'saved-token');
  });

  test('保存が無い・期限切れなら、restoreLogin は何も戻さない', () async {
    final _Fixture f = _Fixture();
    expect(f.client.restoreLogin(), isNull);
    expect(f.client.isAuthenticated, isFalse);

    f.store.save(SavedLogin(
        name: '大滝', token: 'old', isAdmin: false, expiresAtMs: f.now + 10));
    f.now += 10;
    expect(f.client.restoreLogin(), isNull);
    expect(f.client.isAuthenticated, isFalse);
  });

  test('ログアウト（clearSession）で、保存も消える', () async {
    final _Fixture f = _Fixture();
    await f.client.login('八木', 'pw');

    f.client.clearSession();

    expect(f.client.isAuthenticated, isFalse);
    expect(f.store.load(), isNull);
    expect(f.client.restoreLogin(), isNull);
  });

  test('端末の登録を破棄（clearDevice）すると、保存したログインも消える', () async {
    final _Fixture f = _Fixture();
    await f.client.login('八木', 'pw');

    f.client.clearDevice();

    expect(f.store.load(), isNull);
  });
}
