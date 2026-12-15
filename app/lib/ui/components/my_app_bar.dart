import 'package:flutter/material.dart';

import '../../application/constants.dart';

/// AppBar のメニュー項目。
enum AppBarMenu {
  switchView,
  login,
  logout,
  changePassword,
  deviceSettings,
  settings
}

class MyAppBar {
  final String title;
  final String? version;

  /// メニューを出す場合に指定する。null ならメニュー自体を表示しない。
  final void Function(AppBarMenu item)? onMenuSelected;

  /// 表示切り替えの項目名。null なら項目自体を出さない（共有端末など）。
  final String? switchViewLabel;

  /// 共有端末のログイン項目の名前。null なら項目自体を出さない（個人端末など）。
  /// [loggedIn] が true のときは、押すとログアウトになる。
  final String? loginLabel;
  final bool loggedIn;

  const MyAppBar(
      {required this.title,
      this.version,
      this.onMenuSelected,
      this.switchViewLabel,
      this.loginLabel,
      this.loggedIn = false});

  AppBar appBar(BuildContext context) {
    return AppBar(
      // Here we take the value from the MyHomePage object that was created by
      // the App.build method, and use it to set our appbar title.
      title: Text(title),
      actions: [
        if (version != null)
          Padding(
              padding: EdgeInsets.only(right: onMenuSelected == null ? 30 : 8),
              child: Align(
                  alignment: Alignment.centerRight,
                  child: _version(context, version!))),
        if (onMenuSelected != null)
          PopupMenuButton<AppBarMenu>(
            icon: const Icon(Icons.more_vert),
            onSelected: onMenuSelected,
            itemBuilder: (context) => [
              if (switchViewLabel != null)
                PopupMenuItem(
                  value: AppBarMenu.switchView,
                  child: Text(switchViewLabel!),
                ),
              if (loginLabel != null)
                PopupMenuItem(
                  value: loggedIn ? AppBarMenu.logout : AppBarMenu.login,
                  child: Text(loginLabel!),
                ),
              const PopupMenuItem(
                value: AppBarMenu.changePassword,
                child: Text('パスワードの変更'),
              ),
              const PopupMenuItem(
                value: AppBarMenu.deviceSettings,
                child: Text('端末の設定'),
              ),
              const PopupMenuItem(
                value: AppBarMenu.settings,
                child: Text('設定'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _version(BuildContext context, String version) {
    TextStyle? versionTextStyle = Constants.getVersionTextStyle(context);
    return Text('version: $version', style: versionTextStyle);
  }
}
