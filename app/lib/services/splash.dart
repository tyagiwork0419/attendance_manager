// ブラウザでは index.html の起動時のスピナーを消し、それ以外では何もしない。
export 'splash_stub.dart' if (dart.library.html) 'splash_web.dart';
