import '../application/constants.dart';

/// 昼休憩の自動差し引きを、その日だけ外しているか。
///
/// 出勤の打刻の備考に「昼休憩なし」の印があれば外している。
bool isLunchBreakSkipped(List<String>? remarks) {
  return remarks != null && remarks.contains(Constants.lunchBreakSkipRemark);
}

/// 備考に昼休憩の印を付け外しした新しいリストを返す（元のリストは変えない）。
///
/// シートの空の備考は `['']` として読み込まれるので、空文字は取り除く。
/// 他の備考はそのまま残し、印は重複させない。
List<String> withLunchBreakSkipped(List<String>? remarks, bool skipped) {
  final List<String> result = (remarks ?? [])
      .where((String r) => r.isNotEmpty && r != Constants.lunchBreakSkipRemark)
      .toList();
  if (skipped) {
    result.add(Constants.lunchBreakSkipRemark);
  }
  return result;
}
