// ブラウザでは index.html が先読みした結果を受け取り、それ以外では何もしない。
export 'prefetch_stub.dart' if (dart.library.html) 'prefetch_web.dart';
