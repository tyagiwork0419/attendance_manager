// ブラウザでは data URL をダウンロードさせ、それ以外では何もしない。
export 'download_stub.dart' if (dart.library.html) 'download_web.dart';
