import 'dart:convert';

import 'device_storage.dart';

/// ブラウザに覚えておく、ログイン（本人確認したセッション）。
class SavedLogin {
  final String name;

  /// サーバーが発行した、署名付きのセッショントークン。
  final String token;

  /// 管理者か。メニューに「設定」を出すかの表示にだけ使う。権限の判定はサーバーが行う。
  final bool isAdmin;

  /// このセッションが切れる時刻（エポックからのミリ秒）。サーバーが返した有効期限から求める。
  final int expiresAtMs;

  const SavedLogin({
    required this.name,
    required this.token,
    required this.isAdmin,
    required this.expiresAtMs,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'token': token,
        'isAdmin': isAdmin,
        'expiresAtMs': expiresAtMs,
      };
}

/// 最後にログインした人を、ブラウザの localStorage に覚える。
///
/// ブラウザを更新しても、閉じても、ログアウトするか有効期限が切れるまで、その人の画面にする
/// （docs/adr/0014-remember-login.md）。保存するのは最後の 1 人だけ。
/// 読み込めない値（壊れている・期限切れ・必要な項目が無い）は、無いものとして扱う。
class LoginStore {
  static const String storageKey = 'attendance.login';

  final DeviceStorage _storage;
  final int Function() _nowMs;

  LoginStore(this._storage, {int Function()? nowMs})
      : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  void save(SavedLogin login) {
    _storage.write(storageKey, json.encode(login.toJson()));
  }

  /// 保存したログインを返す。無い・壊れている・期限切れなら null（期限切れは消す）。
  SavedLogin? load() {
    final String? raw = _storage.read(storageKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }

    final SavedLogin? login = _parse(raw);
    if (login == null) {
      return null;
    }

    if (_nowMs() >= login.expiresAtMs) {
      clear();
      return null;
    }
    return login;
  }

  void clear() {
    _storage.remove(storageKey);
  }

  static SavedLogin? _parse(String raw) {
    try {
      final Object? decoded = json.decode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final Object? name = decoded['name'];
      final Object? token = decoded['token'];
      final Object? expiresAtMs = decoded['expiresAtMs'];
      if (name is! String ||
          name.isEmpty ||
          token is! String ||
          token.isEmpty ||
          expiresAtMs is! num) {
        return null;
      }
      return SavedLogin(
        name: name,
        token: token,
        isAdmin: decoded['isAdmin'] == true,
        expiresAtMs: expiresAtMs.toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}
