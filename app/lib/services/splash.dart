import 'package:universal_html/html.dart' as html;

/// index.html に置いた起動時のスピナーを消す。
///
/// Flutter が起動しても、最初のデータが届くまでスピナーを出し続けたいので、
/// 消すタイミングは index.html ではなく画面側から指示する。
/// 何度呼んでも、要素が無くても問題ない。
void hideSplash() {
  html.document.getElementById('splash')?.remove();
}
