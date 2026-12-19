import 'dart:convert';
import 'package:http/http.dart' as http;

import 'device_session.dart';
import 'device_storage.dart';
import 'login_store.dart';
import 'prefetch.dart';
import 'prefetch_policy.dart';

/// GAS からのエラー応答。
class GasException implements Exception {
  final String message;

  /// GAS が返すエラー種別。`invalid_credentials` / `unauthorized` など。
  final String? code;

  GasException(this.message, {this.code});

  /// 本人確認が必要。パスワード入力を促す。
  bool get isUnauthorized => code == 'unauthorized';

  /// 端末が未登録または失効している。端末登録からやり直す必要がある。
  bool get isDeviceUnauthorized => code == 'device_unauthorized';

  @override
  String toString() => message;
}

/// 先読みした応答本文を受け取る関数。[url] と [key] が合うときだけ本文を返す。
typedef PrefetchTake = Future<String?> Function(String url, String key);

/// GAS Web アプリとの通信を担う。
///
/// クライアントは認証情報を一切保持しない。GAS 側が所有者権限で動作するため、
/// OAuth のやりとりは不要で、ログインで得たセッショントークンのみを添付する。
class GasClient {
  final String _webAppUrl;
  final DeviceSession _device;

  /// 本人確認用の短命セッション。他人のタイムカードを開くときだけ使う。
  String? _sessionToken;

  /// 本人確認したユーザーが管理者か。サーバーがログイン時に返す。表示の切り替えにだけ使う。
  bool _sessionIsAdmin = false;

  final http.Client _http;

  final PrefetchTake _prefetch;

  /// ログインした人を覚えておく（更新しても、閉じても、ログアウトするまで保つ）。
  final LoginStore _loginStore;

  final int Function() _nowMs;

  /// [httpClient]・[prefetch]・[loginStore]・[nowMs] は、テストで通信・先読み・保存先・時計を
  /// 差し替えるためのもの。
  GasClient(this._webAppUrl, this._device,
      {http.Client? httpClient,
      PrefetchTake? prefetch,
      LoginStore? loginStore,
      int Function()? nowMs})
      : _http = httpClient ?? http.Client(),
        _prefetch = prefetch ?? takePrefetched,
        _loginStore = loginStore ?? LoginStore(DeviceStorage()),
        _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  bool get isAuthenticated => _sessionToken != null;

  bool get isDeviceRegistered => _device.isRegistered;

  /// この端末の名義。共有端末なら null。
  String? get deviceUser => _device.user;

  bool get isSessionAdmin => _sessionIsAdmin;

  /// ログアウト。覚えていたログインも消す。
  void clearSession() {
    _sessionToken = null;
    _sessionIsAdmin = false;
    _loginStore.clear();
  }

  /// 覚えていたログインがあれば、セッションとして戻し、その人の名前を返す（無ければ null）。
  /// 期限が切れていたら戻さない。起動時に一度呼ぶ。
  String? restoreLogin() {
    final SavedLogin? saved = _loginStore.load();
    if (saved == null) {
      return null;
    }
    _sessionToken = saved.token;
    _sessionIsAdmin = saved.isAdmin;
    return saved.name;
  }

  /// CORS プリフライト(OPTIONS)を避けるため text/plain で送る。
  /// GAS Web アプリは OPTIONS を処理できないため application/json は使えない。
  static const Map<String, String> _headers = {
    'Content-Type': 'text/plain;charset=utf-8',
  };

  Future<dynamic> _send(Map<String, dynamic> payload) async {
    // 本人確認済みのセッションがあれば添える。管理者向けの操作は、パスワードの代わりに
    // これと端末の登録でサーバーが確認する。
    if (_sessionToken != null && !payload.containsKey('token')) {
      payload['token'] = _sessionToken;
    }
    final http.Response response = await _http.post(
      Uri.parse(_webAppUrl),
      headers: _headers,
      body: json.encode(payload),
    );

    if (response.statusCode != 200) {
      throw GasException('通信に失敗しました (HTTP ${response.statusCode})');
    }

    return _decode(response.body);
  }

  /// サーバーの応答本文（JSON）を解釈して、成功なら result を返し、失敗なら例外にする。
  /// 通信した応答と、先読みした応答の、どちらにも同じ解釈を使う。
  dynamic _decode(String body) {
    final Map<String, dynamic> decoded;
    try {
      decoded = json.decode(body) as Map<String, dynamic>;
    } catch (_) {
      // GAS が HTML のエラーページを返した場合など。
      throw GasException('サーバーの応答を解釈できませんでした');
    }

    if (decoded['ok'] != true) {
      throw GasException(
        decoded['error']?.toString() ?? '不明なエラー',
        code: decoded['code']?.toString(),
      );
    }

    return decoded['result'];
  }

  /// ログイン画面に表示する名前の一覧。パスワード情報は含まれない。
  Future<List<String>> getUserNames() async {
    final dynamic result = await _send({'action': 'getUsers'});
    if (result is! List) {
      return const [];
    }
    return result.map((dynamic e) => e.toString()).toList();
  }

  /// 認証は GAS 側で行う。成功時のみセッショントークンを保持する。
  ///
  /// パスワードが違う場合は false を返す。通信エラー等は [GasException] を投げる。
  Future<bool> login(String name, String password) async {
    try {
      final dynamic result = await _send({
        'action': 'login',
        'name': name,
        'password': password,
      });
      final Map<String, dynamic> map = result as Map<String, dynamic>;
      _sessionToken = map['token'] as String;
      _sessionIsAdmin = map['isAdmin'] == true;

      // サーバーが返した有効期限まで、この人を覚えておく。期限が分からなければ覚えない。
      final Object? expiresIn = map['expiresIn'];
      if (expiresIn is num) {
        _loginStore.save(SavedLogin(
          name: (map['name'] as String?) ?? name,
          token: _sessionToken!,
          isAdmin: _sessionIsAdmin,
          expiresAtMs: _nowMs() + (expiresIn * 1000).toInt(),
        ));
      }
      return true;
    } on GasException catch (e) {
      if (e.code == 'invalid_credentials') {
        return false;
      }
      rethrow;
    }
  }

  /// この端末を登録する。以後は端末トークンだけでデータ操作ができる。
  ///
  /// [shared] を true にすると共有端末として登録し、名義を持たせない。
  /// その場合タイムカードの閲覧には都度パスワードが必要になる。
  ///
  /// パスワードが違う場合は false を返す。
  Future<bool> registerDevice(
    String name,
    String password, {
    required String label,
    required bool shared,
  }) async {
    try {
      final dynamic result = await _send({
        'action': 'registerDevice',
        'name': name,
        'password': password,
        'label': label,
        'shared': shared,
      });

      final Map<String, dynamic> map = result as Map<String, dynamic>;
      _device.save(map['token'] as String, map['user'] as String?);
      return true;
    } on GasException catch (e) {
      if (e.code == 'invalid_credentials') {
        return false;
      }
      rethrow;
    }
  }

  /// パスワードを変更する。現在のパスワードによる本人確認を伴う。
  ///
  /// 現在のパスワードが違う場合や新しいパスワードが条件を満たさない場合は
  /// [GasException] を投げる。呼び出し側でメッセージをそのまま表示できる。
  Future<void> changePassword(
    String name, {
    required String currentPassword,
    required String newPassword,
  }) async {
    await _send({
      'action': 'changePassword',
      'name': name,
      'currentPassword': currentPassword,
      'newPassword': newPassword,
      'deviceToken': _device.token,
    });
  }

  /// この端末を共有端末にするか、特定の人の端末にするかを切り替える。
  ///
  /// 名義の変更は所持者の権限に直結するので、その人のパスワードで本人確認する。
  /// パスワードが違う場合は false を返す。
  Future<bool> updateDeviceOwner(
    String name,
    String password, {
    required bool shared,
  }) async {
    try {
      final dynamic result = await _send({
        'action': 'updateDeviceOwner',
        'name': name,
        'password': password,
        'shared': shared,
        'deviceToken': _device.token,
      });

      final Map<String, dynamic> map = result as Map<String, dynamic>;
      _device.save(_device.token!, map['user'] as String?);
      return true;
    } on GasException catch (e) {
      if (e.code == 'invalid_credentials') {
        return false;
      }
      rethrow;
    }
  }

  /// この端末を共有端末にする。パスワードは要らない（持ち主が権限を持つ人であることが
  /// 確認になる）。個人の端末に戻すときは [updateDeviceOwner] でパスワードが要る。
  Future<void> switchToSharedDevice() async {
    await _send({
      'action': 'switchToSharedDevice',
      'deviceToken': _device.token,
    });
    _device.save(_device.token!, null);
  }

  /// この端末の持ち主（共有端末なら空）と、その人が管理者かどうか。
  ///
  /// 「設定」メニューを出すかの表示にだけ使う。権限の判定はサーバーが行う。
  Future<Map<String, dynamic>> getDeviceInfo() async {
    final dynamic result = await _send({
      'action': 'getDeviceInfo',
      'deviceToken': _device.token,
    });
    return result as Map<String, dynamic>;
  }

  /// 管理者設定画面を開く。管理者でなければ [GasException] を投げる
  /// （`admin_required` / 本人確認が要るときは `unauthorized`）。
  ///
  /// パスワードは送らない。サーバーが、端末の持ち主かログイン済みのセッションで確認する。
  Future<Map<String, dynamic>> getAdminSettings() async {
    final dynamic result = await _send({
      'action': 'getAdminSettings',
      'deviceToken': _device.token,
    });
    return result as Map<String, dynamic>;
  }

  /// 招待文に入れる、対象ユーザーの名前と今のパスワードを取得する。
  ///
  /// 管理者のみ（パスワードは送らない）。サーバー側では何も書き換えない。
  Future<Map<String, dynamic>> getInviteCredentials(String target) async {
    final dynamic result = await _send({
      'action': 'getInviteCredentials',
      'target': target,
      'deviceToken': _device.token,
    });
    return result as Map<String, dynamic>;
  }

  /// 共有端末の権限の一覧（名前・管理者か・権限の有無）。管理者のみ。
  Future<List<Map<String, dynamic>>> getSharedDevicePermissions() async {
    final dynamic result = await _send({
      'action': 'getSharedDevicePermissions',
      'deviceToken': _device.token,
    });
    return (result as List)
        .map((dynamic e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// ユーザーに共有端末の権限を付与・解除する。管理者のみ。
  Future<Map<String, dynamic>> setSharedDevicePermission(
    String target,
    bool allowed,
  ) async {
    final dynamic result = await _send({
      'action': 'setSharedDevicePermission',
      'target': target,
      'allowed': allowed,
      'deviceToken': _device.token,
    });
    return result as Map<String, dynamic>;
  }

  /// その年の休日（日本の祝日と会社の休日）の一覧。管理者のみ。
  /// 各要素は `date`（yyyy/MM/dd）・`name`・`kind`（`national` / `company`）。
  Future<List<Map<String, dynamic>>> getHolidayList(int year) async {
    final dynamic result = await _send({
      'action': 'getHolidayList',
      'year': year,
      'deviceToken': _device.token,
    });
    return (result as List)
        .map((dynamic e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// 会社の休日を、開始日〜終了日（省略可）の各日に追加する。追加した件数を返す。管理者のみ。
  ///
  /// 休日の名前は `holidayName` で送る（`name` は管理者の確認用の項目と紛らわしいため）。
  Future<int> addCompanyHolidays({
    required String startDate,
    String? endDate,
    required String name,
  }) async {
    final dynamic result = await _send({
      'action': 'addCompanyHolidays',
      'startDate': startDate,
      if (endDate != null) 'endDate': endDate,
      'holidayName': name,
      'deviceToken': _device.token,
    });
    return ((result as Map)['added'] as num).toInt();
  }

  /// 休日を1件削除する（日付と種別で指定）。削除できたら true。管理者のみ。
  Future<bool> deleteHoliday(String date, String kind) async {
    final dynamic result = await _send({
      'action': 'deleteHoliday',
      'date': date,
      'kind': kind,
      'deviceToken': _device.token,
    });
    return (result as Map)['removed'] == true;
  }

  /// その年の日本の祝日を内閣府のデータから取り込み直す。足した件数を返す。管理者のみ。
  Future<int> importNationalHolidays(int year) async {
    final dynamic result = await _send({
      'action': 'importNationalHolidays',
      'year': year,
      'deviceToken': _device.token,
    });
    return ((result as Map)['added'] as num).toInt();
  }

  /// 設定を更新する。管理者のみ（パスワードは送らない）。
  Future<Map<String, dynamic>> updateSettings(
    Map<String, dynamic> settings,
  ) async {
    final dynamic result = await _send({
      'action': 'updateSettings',
      'settings': settings,
      'deviceToken': _device.token,
    });
    return result as Map<String, dynamic>;
  }

  /// 端末登録を解除する。サーバー側で revoke された場合にも使う。
  void clearDevice() {
    _device.clear();
    clearSession();
  }

  /// 先読みした応答があれば、その result を返す（無ければ null）。
  ///
  /// 先読みが失敗していた・エラーだった・壊れていたときは null を返し、呼び出し側が
  /// 通常どおり通信し直す。ただし端末の失効は、やり直しても同じなのでそのまま例外にする。
  Future<dynamic> _fromPrefetch(String functionName, Object parameters) async {
    final String? key = prefetchKey(functionName, parameters);
    if (key == null) {
      return null;
    }
    final String? body = await _prefetch(_webAppUrl, key);
    if (body == null) {
      return null;
    }
    try {
      return _decode(body);
    } on GasException catch (e) {
      if (e.isDeviceUnauthorized) {
        rethrow;
      }
      return null;
    }
  }

  /// データ操作を呼び出す。戻り値は既存の呼び出し側に合わせて JSON 文字列。
  ///
  /// 端末が失効していた場合はローカルの登録も破棄する。そうしないと
  /// 使えないトークンを送り続けることになる。
  Future<String> post(String functionName, Object parameters) async {
    final Map<String, dynamic> payload = {
      'action': functionName,
      'parameters': parameters,
      'deviceToken': _device.token,
    };
    if (_sessionToken != null) {
      payload['token'] = _sessionToken;
    }

    try {
      final dynamic result =
          await _fromPrefetch(functionName, parameters) ?? await _send(payload);
      return result is String ? result : json.encode(result);
    } on GasException catch (e) {
      if (e.isDeviceUnauthorized) {
        clearDevice();
      }
      rethrow;
    }
  }
}
