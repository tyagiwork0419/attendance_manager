import 'dart:convert';

import 'package:attendance_manager/services/device_session.dart';
import 'package:attendance_manager/services/gas_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const String _url = 'https://example.test/api';

const Map<String, Object> _today = {
  'fileName': '2026年',
  'sheetName': '12月',
  'dateTime': '2026/12/16 09:30:00',
};
const String _todayKey = 'selectByDate|2026年|12月|2026/12/16';

String _ok(Object result) => json.encode({'ok': true, 'result': result});

class _Fixture {
  final List<Map<String, dynamic>> sent = [];
  final List<String> asked = [];
  late final GasClient client;
  late final DeviceSession session;

  /// [prefetched] は URL と鍵が合うときに先読みから返す本文（無ければ null）。
  _Fixture({String? prefetched, String httpBody = ''}) {
    session = DeviceSession()..save('device-token', '山田');
    final http.Client httpClient = MockClient((http.Request request) async {
      sent.add(json.decode(request.body) as Map<String, dynamic>);
      return http.Response.bytes(
          utf8.encode(httpBody.isEmpty ? _ok(['http']) : httpBody), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    client = GasClient(_url, session, httpClient: httpClient,
        prefetch: (String url, String key) async {
      asked.add('$url $key');
      return (url == _url && key == _todayKey) ? prefetched : null;
    });
  }
}

void main() {
  test('先読みがあれば、通信せずにその結果を使う', () async {
    final _Fixture f = _Fixture(prefetched: _ok(['prefetched']));

    final String result = await f.client.post('selectByDate', _today);

    expect(json.decode(result), ['prefetched']);
    expect(f.sent, isEmpty);
    expect(f.asked, ['$_url $_todayKey']);
  });

  test('先読みが無ければ、通常どおり通信する', () async {
    final _Fixture f = _Fixture();

    final String result = await f.client.post('selectByDate', _today);

    expect(json.decode(result), ['http']);
    expect(f.sent, hasLength(1));
  });

  test('日が違えば先読みは使わない', () async {
    final _Fixture f = _Fixture(prefetched: _ok(['prefetched']));

    final String result = await f.client.post('selectByDate', {
      'fileName': '2026年',
      'sheetName': '12月',
      'dateTime': '2026/12/15 09:30:00',
    });

    expect(json.decode(result), ['http']);
    expect(f.sent, hasLength(1));
  });

  test('先読みの対象でない操作は先読みを見に行かない', () async {
    final _Fixture f = _Fixture(prefetched: _ok(['prefetched']));

    await f.client.post('insertRows', _today);

    expect(f.asked, isEmpty);
    expect(f.sent, hasLength(1));
  });

  test('先読みの結果がエラーなら、使わずに通常どおりもう一度通信する', () async {
    final _Fixture f = _Fixture(
        prefetched:
            json.encode({'ok': false, 'error': 'x', 'code': 'internal_error'}));

    final String result = await f.client.post('selectByDate', _today);

    expect(json.decode(result), ['http']);
    expect(f.sent, hasLength(1));
  });

  test('先読みの結果が壊れていても、通常どおり通信する', () async {
    final _Fixture f = _Fixture(prefetched: '<html>not json</html>');

    final String result = await f.client.post('selectByDate', _today);

    expect(json.decode(result), ['http']);
  });

  test('先読みの結果が端末の失効なら、端末の登録を破棄して例外にする', () async {
    final _Fixture f = _Fixture(
        prefetched: json.encode({
      'ok': false,
      'error': 'この端末は登録されていません',
      'code': 'device_unauthorized',
    }));
    expect(f.client.isDeviceRegistered, isTrue);

    await expectLater(
      f.client.post('selectByDate', _today),
      throwsA(isA<GasException>()
          .having((GasException e) => e.isDeviceUnauthorized, 'code', isTrue)),
    );

    expect(f.client.isDeviceRegistered, isFalse);
    expect(f.sent, isEmpty);
  });
}
