// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// 端末トークンの保存先。ブラウザの localStorage に置く。
class DeviceStorage {
  String? read(String key) => html.window.localStorage[key];

  void write(String key, String value) {
    html.window.localStorage[key] = value;
  }

  void remove(String key) {
    html.window.localStorage.remove(key);
  }
}
