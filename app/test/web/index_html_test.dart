import 'dart:io';

import 'package:attendance_manager/application/constants.dart';
import 'package:attendance_manager/services/device_session.dart';
import 'package:flutter_test/flutter_test.dart';

/// 起動を速くするため、index.html のスクリプトが Flutter 本体の読み込みと並行して
/// 今日のデータを先に取りに行く。Dart 側と同じ前提（URL・保存キー・鍵の形式）で
/// 書かれていることを確かめる。
void main() {
  final String html = File('web/index.html').readAsStringSync();

  test('API の URL は Dart 側（Constants.webAppUrl）と同じ', () {
    expect(html, contains(Constants.webAppUrl));
  });

  test('端末トークンは Dart 側の保存キーで localStorage から読む', () {
    expect(html, contains(DeviceSession.tokenKey));
  });

  test('先読みの鍵は Dart 側と同じ形式（selectByDate|年|月|日）', () {
    expect(html, contains("'selectByDate|'"));
    expect(html, contains('window.__prefetch'));
  });

  test('先読みは Flutter 本体（flutter.js）の読み込みより前に始める', () {
    final int prefetch = html.indexOf('window.__prefetch =');
    final int flutter = html.indexOf('src="flutter.js"');
    expect(prefetch, greaterThan(-1));
    expect(flutter, greaterThan(-1));
    expect(prefetch, lessThan(flutter));
  });
}
