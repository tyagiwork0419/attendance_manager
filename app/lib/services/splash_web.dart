// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// index.html に置いた起動時のスピナーを消す。
///
/// 画面の最初のフレームが描画されたら、データを待たずに消す（データは画面の中の
/// 読み込み表示で待つ）。何度呼んでも、要素が無くても問題ない。
void hideSplash() {
  html.document.getElementById('splash')?.remove();
}
