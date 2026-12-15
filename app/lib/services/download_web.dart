// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// [href]（data URL）を、[fileName] という名前でブラウザにダウンロードさせる。
void downloadDataUrl({required String href, required String fileName}) {
  html.AnchorElement(href: href)
    ..setAttribute('download', fileName)
    ..click();
}
