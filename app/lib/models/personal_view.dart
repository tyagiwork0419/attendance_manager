import 'attend_data.dart';

/// 「自分の画面」を出す対象者の名前。全員の画面なら null。
///
/// - 名前固定の画面（タイムカードから開く）は、そもそも対象外。
/// - 個人端末は、端末の持ち主。メニューでログアウトすると共有端末と同じ扱いになる
///   （[loggedOut]）。
/// - 共有端末は、メニューからログインした人（未ログインなら全員の画面）。
String? personalViewName({
  String? deviceUser,
  String? loggedInName,
  String? fixedName,
  bool loggedOut = false,
}) {
  if (fixedName != null) {
    return null;
  }
  final String? owner = loggedOut ? null : deviceUser;
  return owner ?? loggedInName;
}

/// [name] の分だけに絞る。null なら絞らず全員分を返す。
List<AttendData> filterByName(List<AttendData> data, String? name) {
  if (name == null) {
    return data;
  }
  return data.where((AttendData d) => d.name == name).toList();
}

/// 打刻ボタンを出すか。共有端末は常に出す。個人端末は自分の画面のときだけで、
/// ログアウトして全員の画面になっているときは、他人の分を入力できないよう出さない。
bool canPunch({String? deviceUser, String? viewName}) {
  return deviceUser == null || viewName != null;
}

/// 打刻ボタンの代わりに、大きな「ログイン」ボタンを出すか。
/// 個人端末でログアウト中（全員の画面）のときだけ。
bool canShowLoginButton({String? deviceUser, String? viewName}) {
  return deviceUser != null && viewName == null;
}

/// メニューに「設定」を出すか。自分の画面の人が管理者のときだけ。
///
/// 持ち主の画面なら [ownerIsAdmin]、メニューからログインした人の画面なら
/// [loggedInIsAdmin] で決める。表示の切り替えだけで、権限の判定はサーバーが行う。
bool canOpenSettings({
  String? viewName,
  String? loggedInName,
  bool ownerIsAdmin = false,
  bool loggedInIsAdmin = false,
}) {
  if (viewName == null) {
    return false;
  }
  return loggedInName != null ? loggedInIsAdmin : ownerIsAdmin;
}
