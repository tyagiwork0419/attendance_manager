/// アプリのURLを返す。クエリとフラグメントは取り除く。
///
/// GitHub Pages のようなサブパス配信（`/attendance_manager/`）はそのまま残す。
String appUrlFrom(Uri base) {
  return Uri(
    scheme: base.scheme,
    host: base.host,
    port: base.hasPort ? base.port : null,
    path: base.path,
  ).toString();
}

/// LINE で送る招待文。名前とパスワードで端末登録してもらう。
String buildInviteMessage({
  required String appUrl,
  required String name,
  required String password,
}) {
  return '勤怠管理アプリへの招待です。\n'
      'URL: $appUrl\n'
      '名前: $name\n'
      'パスワード: $password\n'
      'はじめにこの名前とパスワードで端末を登録してください。\n'
      '登録後、メニューの「パスワードの変更」からご自身のパスワードに変更をお願いします。';
}

/// LINE の共有画面を開く URL。本文は URL エンコードして渡す。
///
/// `Uri.https` のクエリは、空白を `+`（フォーム形式）にする。LINE の共有画面はこれを
/// 空白に戻さず、「パスワード:+222222」のように `+` がそのまま出てしまう。
/// そのため、空白を `%20` にする `Uri.encodeComponent` で、本文を自分でエンコードする。
String buildLineShareUrl(String text) {
  return 'https://line.me/R/share?text=${Uri.encodeComponent(text)}';
}
