/// 先読みしたデータを使うかどうかの決まり。ブラウザに依存しないのでテストできる。
///
/// 起動を速くするため、index.html のスクリプトが Flutter 本体の読み込みと並行して
/// 今日のデータを先に取りに行く。ここはその結果を、同じ要求のときだけ、
/// 古くなければ、一度だけ使うための決まり。

/// 先読みの結果を使ってよい長さ。これより古いデータは捨てて、取り直す。
const int prefetchMaxAgeMs = 60 * 1000;

/// [functionName] の要求が先読みの対象なら、その鍵を返す。対象でなければ null。
///
/// 対象は今日のデータの取得（selectByDate）だけ。鍵は年・月・日で決まり、時刻は含めない
/// （サーバーは日付だけで絞るため）。index.html の同名の鍵と同じ形式にそろえる。
String? prefetchKey(String functionName, Object parameters) {
  if (functionName != 'selectByDate' || parameters is! Map) {
    return null;
  }
  final Object? fileName = parameters['fileName'];
  final Object? sheetName = parameters['sheetName'];
  final Object? dateTime = parameters['dateTime'];
  if (fileName is! String || sheetName is! String || dateTime is! String) {
    return null;
  }
  // 'yyyy/MM/dd HH:mm:ss' の日付の部分（10文字）。
  if (dateTime.length < 10) {
    return null;
  }
  return 'selectByDate|$fileName|$sheetName|${dateTime.substring(0, 10)}';
}

/// 先読みを始めた時刻から [prefetchMaxAgeMs] 以内なら新しい。
/// 時計が戻っていた（開始より現在が前）場合は使わない。
bool isPrefetchFresh({required int startedAtMs, required int nowMs}) {
  final int age = nowMs - startedAtMs;
  return age >= 0 && age <= prefetchMaxAgeMs;
}
