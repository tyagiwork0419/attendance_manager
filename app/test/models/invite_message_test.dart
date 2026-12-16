import 'package:attendance_manager/models/invite_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('appUrlFrom', () {
    test('クエリとフラグメントを取り除き、サブパスは残す', () {
      final Uri base =
          Uri.parse('https://example.github.io/attendance_manager/?x=1#/top');

      expect(appUrlFrom(base), 'https://example.github.io/attendance_manager/');
    });

    test('ルート配信でもそのまま使える', () {
      expect(appUrlFrom(Uri.parse('http://localhost:8080/')),
          'http://localhost:8080/');
    });
  });

  group('buildInviteMessage', () {
    final String message = buildInviteMessage(
      appUrl: 'https://example.github.io/attendance_manager/',
      name: '大滝',
      password: '222222',
    );

    test('URL・名前・パスワードを含む', () {
      expect(message, contains('https://example.github.io/attendance_manager/'));
      expect(message, contains('名前: 大滝'));
      expect(message, contains('パスワード: 222222'));
    });

    test('登録後にパスワードを変更するよう案内する', () {
      expect(message, contains('パスワードの変更'));
    });
  });

  test('LINE の共有URLは本文を URL エンコードして渡す', () {
    final String url = buildLineShareUrl('名前: 大滝\nURL: https://a.test/?q=1');

    expect(url, startsWith('https://line.me/R/share?text='));
    final Uri parsed = Uri.parse(url);
    expect(parsed.queryParameters['text'], '名前: 大滝\nURL: https://a.test/?q=1');
  });

  test('LINE の共有URLでは、空白を + にしない（LINE は + をそのまま表示する）', () {
    final String text = buildInviteMessage(
      appUrl: 'https://example.github.io/attendance_manager/',
      name: '大滝',
      password: 'a+b c',
    );
    final String url = buildLineShareUrl(text);

    expect(url, isNot(contains('+')));
    expect(url, contains('%20'));
    // 本文の + は %2B になり、受け取った側で元の + に戻る。
    expect(url, contains('%2B'));
    expect(url, 'https://line.me/R/share?text=${Uri.encodeComponent(text)}');
  });
}
