// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
// ignore: avoid_web_libraries_in_flutter
import 'dart:js_util' as js_util;

import 'prefetch_policy.dart';

/// index.html のスクリプトが始めた先読み（`window.__prefetch`）の結果を受け取る。
///
/// 使えるのは、URL と鍵が同じで、まだ新しいときだけ。受け取ったら（一度だけ）空にする。
/// 取れなかった・合わない・古いときは null を返し、呼び出し側が通常どおり通信する。
Future<String?> takePrefetched(String url, String key) async {
  try {
    final Object? entry = js_util.getProperty<Object?>(html.window, '__prefetch');
    if (entry == null) {
      return null;
    }
    if (js_util.getProperty<Object?>(entry, 'url') != url ||
        js_util.getProperty<Object?>(entry, 'key') != key) {
      return null;
    }

    // 一度だけ使う。待っている間に別の要求が同じ結果を使わないようにする。
    js_util.setProperty(html.window, '__prefetch', null);

    final num startedAt = js_util.getProperty<num>(entry, 'at');
    if (!isPrefetchFresh(
        startedAtMs: startedAt.toInt(),
        nowMs: DateTime.now().millisecondsSinceEpoch)) {
      return null;
    }

    final Object? body = await js_util
        .promiseToFuture<Object?>(js_util.getProperty<Object>(entry, 'promise'));
    return body is String ? body : null;
  } catch (_) {
    return null;
  }
}
