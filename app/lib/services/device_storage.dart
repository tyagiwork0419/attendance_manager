// ブラウザでは localStorage、それ以外（テストなど）ではメモリに保存する。
export 'device_storage_memory.dart'
    if (dart.library.html) 'device_storage_web.dart';
