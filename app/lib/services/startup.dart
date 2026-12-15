import 'dart:async';
import 'dart:ui' show VoidCallback;

/// 最初の画面に必要なデータ（[first]）を先にして、そのほかの読み込み（[callback]）を後に回す。
///
/// 起動直後に何本もの通信を同時に送ると、サーバーが同時に起動されて、肝心の
/// 今日のデータが遅くなる。[first] が終わったら（成功・失敗とも）[callback] を呼ぶ。
/// [first] がいつまでも終わらなくても、[timeout] 後には呼ぶ。[callback] は一度だけ。
void runAfterFirstLoad(
  Future<void> first,
  VoidCallback callback, {
  Duration timeout = const Duration(seconds: 4),
}) {
  bool called = false;
  Timer? timer;

  void fire() {
    if (called) {
      return;
    }
    called = true;
    timer?.cancel();
    callback();
  }

  timer = Timer(timeout, fire);
  first.then((_) => fire(), onError: (Object _) => fire());
}
