import 'package:flutter/material.dart';

class Constants {
  //const Constants();

  static const String version = '0.0.69';

  /// バックエンドのエンドポイント（Vercel Functions。旧GAS Web アプリから移行済み）。
  ///
  /// Web ビルドの成果物はすべてブラウザに配信されるため、ここには秘密情報を
  /// 置けない。認証情報はサーバー側（サービスアカウント）が保持し、クライアントは
  /// ログインで得たセッショントークンのみを扱う。
  /// セットアップ手順は server/README.md を参照。旧GASのデプロイは切り戻し用に
  /// 残っている（docs/adr/0001-execution-layer-migration.md 参照）。
  static const String webAppUrl = String.fromEnvironment(
    'GAS_WEB_APP_URL',
    defaultValue: 'https://attendance-manager-backend-kappa.vercel.app/api/exec',
  );

  /// 出勤の打刻の備考に入れる、その日だけ昼休憩の差し引きを外す印。
  static const String lunchBreakSkipRemark = '昼休憩なし';

  /// 昼休憩を差し引いた組の備考。
  static const String lunchBreakDeductedRemark = '昼休憩 -1h';

  /// タイムカード画面の注記。計算の規則は TimecardData の `lunchBreakApplicable`。
  static const String lunchBreakNote =
      '※平日に11時台までに出勤し、14時以降に退勤した日は、昼休憩として1時間を差し引いています。'
      '昼休憩を取らなかった日は、その日の「編集」画面で外せます。';

  /// 集計画面の注記。
  static const String lunchBreakSummaryNote =
      '※総労働時間は、平日に11時台までに出勤し14時以降に退勤した日の昼休憩（1時間）を差し引いた時間です。';

  static const double paddingMiddium = 10;
  static const String locale = 'ja';

  /// 1日の所定労働時間。これを超えた分を残業として集計する。
  /// 就業規則が変わったらここを直す。
  static const double standardWorkHoursPerDay = 8;

  static const EdgeInsets topBottomPadding = EdgeInsets.fromLTRB(
      0, Constants.paddingMiddium, 0, Constants.paddingMiddium);
  static const EdgeInsets allPadding = EdgeInsets.all(Constants.paddingMiddium);
  static const Duration wait100Milliseconds = Duration(milliseconds: 100);

  static const Color yellow = Color.fromARGB(255, 243, 236, 143);
  static const Color green = Color.fromARGB(255, 210, 255, 212);
  static const Color red = Color.fromARGB(255, 255, 213, 227);
  static const Color gray = Color.fromARGB(255, 218, 218, 218);
  static const Color brown = Color.fromARGB(255, 202, 150, 107);

  static TextStyle getVersionTextStyle(BuildContext context) {
    return TextStyle(
        color: Colors.white,
        fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize);
  }

  static TextStyle getButtonTextStyle(BuildContext context) {
    return TextStyle(
        color: Colors.white,
        fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize);
  }
}
