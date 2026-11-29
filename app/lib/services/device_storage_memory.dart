/// 端末トークンの保存先。ブラウザ以外ではメモリ上に持つ（テスト用）。
class DeviceStorage {
  final Map<String, String> _map = {};

  String? read(String key) => _map[key];

  void write(String key, String value) {
    _map[key] = value;
  }

  void remove(String key) {
    _map.remove(key);
  }
}
