import 'dart:async';
import 'dart:math';

import 'package:attendance_manager/ui/components/command_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_expandable_table/flutter_expandable_table.dart';
import 'package:intl/intl.dart';

import '../../models/attend_data.dart';
import '../../models/lunch_break.dart';
import '../../models/personal_view.dart';
import '../../services/attendance_service.dart';
import '../../services/gas_client.dart';
import '../../services/splash.dart';
import '../../application/constants.dart';

import '../components/data_table_view.dart';
import '../components/dialogs/change_password_dialog.dart';
import '../components/dialogs/delete_dialog.dart';
import '../components/dialogs/login_dialog.dart';
import '../components/dialogs/personal_device_dialog.dart';
import '../components/dialogs/error_dialog.dart';
import '../../services/startup.dart';
import '../components/my_app_bar.dart';
import 'settings_page.dart';

//import 'package:linked_scroll_controller/linked_scroll_controller.dart';

class MyHomePage extends StatefulWidget {
  const MyHomePage(
      {super.key,
      required this.title,
      required this.attendanceService,
      required this.onDeviceRevoked,
      this.initialDate,
      this.fixedName,
      this.onInitialLoaded});

  final String title;
  final AttendanceService attendanceService;

  /// 端末が失効していた場合に呼ばれる。登録画面へ戻すために使う。
  final VoidCallback onDeviceRevoked;

  /// 開いたときに表示する日付。省略時は今日。
  ///
  /// タイムカードの編集ボタンから特定の日を開くために使う。
  final DateTime? initialDate;

  /// 打刻対象をこの名前に固定する。指定時は名前選択ボタンも出さない。
  ///
  /// タイムカードから開く場合、そのタイムカードの持ち主で固定したいため
  /// （共有端末の名前選択に頼ると、押し間違えて別人の分に打刻できてしまう）。
  final String? fixedName;

  /// 最初の画面のデータが届いたあとに、一度だけ呼ばれる（届かなくても数秒後に呼ばれる）。
  ///
  /// 休日・設定の先読みなど、最初の画面に要らない読み込みを後に回すために使う。
  final VoidCallback? onInitialLoaded;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  final List<DataRow> _dataRowList = [];

  //late GasClient _gasClient;
  late AttendanceService _attendanceService;

  //late LinkedScrollControllerGroup _verticalLinkedControllers;
  //late LinkedScrollControllerGroup _horizontalLinkedControllers;
  //late ScrollController _bodyController;
  //final ScrollController _scrollController = ScrollController();

  late DateTime _clockDate;
  late DateTime _selectedDate;

  final List<AttendData> _dataList = [];
  late bool _isLoading;

  /// 名前一覧は GAS 側から取得する。クライアントには保持しない。
  List<String> _userNames = [];

  int _choiceIndex = 0;

  /// メニューからログインした人。画面上の状態だけで、保存しない。
  /// ログインしている間は、その人の自分の画面になる。
  String? _loggedInName;

  /// 端末の持ち主が管理者か。個人端末で起動時にサーバーから取る。
  bool _ownerIsAdmin = false;

  /// 端末の持ち主に共有端末の権限があるか。個人端末で起動時にサーバーから取る。
  bool _ownerCanShare = false;

  /// メニューからログインした人が管理者か。ログイン時にサーバーが返した値。
  bool _loggedInIsAdmin = false;

  /// 個人端末でメニューからログアウトしたか。画面上の状態だけで、保存しない。
  /// ログアウトすると、端末の登録はそのまま、画面だけ共有端末と同じ動きになる。
  bool _loggedOut = false;

  /// いま持ち主として扱う人。個人端末でログアウト中、共有端末では null。
  String? get _activeDeviceUser =>
      _loggedOut ? null : _attendanceService.deviceUser;

  /// 自分の画面の対象者。全員の画面なら null。
  String? get _viewName => personalViewName(
      deviceUser: _attendanceService.deviceUser,
      loggedInName: _loggedInName,
      fixedName: widget.fixedName,
      loggedOut: _loggedOut);

  /// 表に出すデータ。自分の画面では自分の分だけに絞る。
  List<AttendData> get _visibleData => filterByName(_dataList, _viewName);

  /// この端末が個人名義かどうか。個人名義なら打刻対象はその人に固定され、
  /// 名前選択ボタンは表示しない（共有端末でのみ選ばせる）。
  bool get _isPersonalDevice => _attendanceService.deviceUser != null;

  String get _chooseName {
    if (widget.fixedName != null) {
      return widget.fixedName!;
    }
    final String? deviceUser = _activeDeviceUser;
    if (deviceUser != null) {
      return deviceUser;
    }
    if (_loggedInName != null) {
      return _loggedInName!;
    }
    if (_choiceIndex >= _userNames.length) {
      return '';
    }
    return _userNames[_choiceIndex];
  }

  @override
  void initState() {
    super.initState();

    //_horizontalLinkedControllers = LinkedScrollControllerGroup();
    //_verticalLinkedControllers = LinkedScrollControllerGroup();
    //_bodyController = _verticalLinkedControllers.addAndGet();

    _attendanceService = widget.attendanceService;

    // 前にログインした人を覚えていれば、更新しても閉じても、その人の画面にする
    // （ログアウトするか、ログインの期限が切れるまで）。タイムカードから開いた画面は名前固定なので対象外。
    // 個人端末の持ち主より、ログインした人を優先するため、ログアウト状態（持ち主を外す）にしておく。
    if (widget.fixedName == null) {
      final String? restored = _attendanceService.restoreLogin();
      if (restored != null) {
        _loggedInName = restored;
        _loggedInIsAdmin = _attendanceService.isSessionAdmin;
        _loggedOut = true;
      }
    }

    DateTime now = DateTime.now();
    _clockDate = now;
    _selectedDate = widget.initialDate ?? now;
    _isLoading = false;

    Timer.periodic(Constants.wait100Milliseconds, (Timer timer) {
      DateTime now = DateTime.now();

      if (_clockDate.difference(now) >= const Duration(minutes: 1)) {
        setState(() {
          _clockDate = now;
        });
      }
    });

    // 画面（表・日付・ボタン）は、データを待たずに先に出す。起動時のスピナーは最初のフレームで消し、
    // データが届くまでは表の上の読み込み表示で待つ（その間、ボタンは押せない）。
    WidgetsBinding.instance.addPostFrameCallback((_) => hideSplash());

    // 最初の画面に必要な今日のデータを最優先にする。名前一覧・持ち主の情報・休日・設定は、
    // それが届いてから（遅くても数秒後に）取りに行く。同時に何本も送ると、
    // サーバーが同時に起動して、肝心の今日のデータが遅くなる。
    final Future<void> first = _getByDateTime(_selectedDate);
    runAfterFirstLoad(first, _loadSecondary);
  }

  /// 最初のデータが届いたあとに読み込むもの。
  void _loadSecondary() {
    if (!mounted) {
      return;
    }
    _loadUserNames();
    _loadOwnerRole();
    widget.onInitialLoaded?.call();
  }

  /// 個人端末の持ち主が管理者かを取得する。「設定」メニューを出すかの表示にだけ使うので、
  /// 取れなくても何も出さず、管理者でない扱いのままにする。
  Future<void> _loadOwnerRole() async {
    if (!_isPersonalDevice) {
      return;
    }
    try {
      final Map<String, dynamic> info = await _attendanceService.getDeviceInfo();
      if (!mounted) {
        return;
      }
      setState(() {
        _ownerIsAdmin = info['isAdmin'] == true;
        _ownerCanShare = info['canShare'] == true;
      });
    } catch (_) {
      // 表示用の情報なので、失敗しても画面は止めない。
    }
  }

  Future<void> _loadUserNames() async {
    try {
      final List<String> names = await _attendanceService.getUserNames();
      if (!mounted) {
        return;
      }
      setState(() {
        _userNames = names;
        if (_choiceIndex >= _userNames.length) {
          _choiceIndex = 0;
        }
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      _handleError(e);
    }
  }

  ExpandableTableCell _createFirstHeaderCell() {
    return DataTableView.buildCell(const Text('名前'), color: Constants.gray);
  }

  List<ExpandableTableHeader> _createHeaders() {
    final List<String> labels = ['時刻', '種類', '削除'];
    final TextStyle? style = Theme.of(context).textTheme.bodyMedium;

    List<ExpandableTableHeader> headers = [];
    for (int i = 0; i < labels.length; ++i) {
      String label = labels[i];
      headers.add(ExpandableTableHeader(
          cell: DataTableView.buildCell(
              Text(
                label,
                style: style,
              ),
              color: Constants.gray)));
    }

    return headers;
  }

  List<ExpandableTableRow> _createRows() {
    List<ExpandableTableRow> rows = [];
    final List<AttendData> visible = _visibleData;
    for (int i = 0; i < visible.length; ++i) {
      AttendData data = visible[i];
      String typeStr = data.type.toStr;
      if (data.type == AttendType.paidHoliday) {
        typeStr = data.remarksToString(', ');
      }

      Color color;
      TextStyle? style = Theme.of(context).textTheme.bodyMedium;

      switch (data.type) {
        case AttendType.clockIn:
          color = Constants.green;
          break;
        case AttendType.clockOut:
          color = Constants.red;
          break;
        case AttendType.paidHoliday:
          color = Constants.yellow;
          break;

        default:
          color = Colors.white;
      }

      ExpandableTableCell dateTime = DataTableView.buildCell(
          Text(data.shortDateTimeStr, style: style),
          color: color);
      ExpandableTableCell type =
          DataTableView.buildCell(Text(typeStr, style: style), color: color);
      ExpandableTableCell delete = DataTableView.buildCell(
          IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () async {
              debugPrint('presseed');
              bool? delete = await showDialog<bool>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) {
                    return const DeleteDialog();
                  });

              if (delete!) {
                _deleteRow(data);
              }
            },
          ),
          color: color);

      ExpandableTableCell firstCell = DataTableView.buildFirstRowCell(
          child: Text(data.name, style: style), color: color);
      List<ExpandableTableCell> cells = [dateTime, type, delete];
      ExpandableTableRow row =
          ExpandableTableRow(firstCell: firstCell, cells: cells);

      rows.add(row);
    }

    return rows;
  }

  DataRow _createDataRowsByAttendData(AttendData data) {
    String name = data.name;
    String dateTime = data.shortDateTimeStr;
    String type = data.type.toStr;
    Color color;
    TextStyle? style = Theme.of(context).textTheme.bodyMedium;

    switch (data.type) {
      case AttendType.clockIn:
        color = Constants.green;
        break;
      case AttendType.clockOut:
        color = Constants.red;
        break;

      default:
        color = Colors.white;
    }

    DataRow dataRow = DataRow(
        color: MaterialStateColor.resolveWith((states) => color),
        cells: [
          DataCell(Text(name, style: style)),
          DataCell(Text(dateTime, style: style)),
          DataCell(Text(type, style: style)),
          DataCell(IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () async {
              debugPrint('presseed');
              bool? delete = await showDialog<bool>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) {
                    return const DeleteDialog();
                  });

              if (delete!) {
                _deleteRow(data);
              }
            },
          )),
        ]);

    return dataRow;
  }

  void _updateDataRow(List<AttendData> results) {
    _dataList.clear();
    _dataList.addAll(results);
    _dataRowList.clear();
    for (int i = 0; i < _dataList.length; ++i) {
      _dataRowList.add(_createDataRowsByAttendData(_dataList[i]));
    }
  }

  void _scrollToEnd() {
    //_verticalLinkedControllers.animateTo(
    //_horizontalLinkedControllers.
    /*
    print('maxScrollExtent = ${_bodyController.position.maxScrollExtent}');
    _horizontalLinkedControllers.animateTo(
        _bodyController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 100),
        curve: Curves.ease);
        */
  }

  Future<void> _getByDateTime(DateTime dateTime) async {
    String sheetId = _attendanceService.getSheetId(dateTime);
    String sheetName = _attendanceService.getSheetName(dateTime);

    try {
      setState(() {
        _isLoading = true;
      });
      List<AttendData> result =
          await _attendanceService.getByDateTime(sheetId, sheetName, dateTime);
      if (!mounted) {
        return;
      }

      setState(() {
        _isLoading = false;
        _updateDataRow(result);
      });
      await Future.delayed(Constants.wait100Milliseconds);
      if (!mounted) {
        return;
      }

      setState(() {
        _scrollToEnd();
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      _handleError(e);
    }
  }

  Future<void> _onMenuSelected(AppBarMenu item) async {
    switch (item) {
      case AppBarMenu.login:
        await _login();
        break;
      case AppBarMenu.logout:
        _logout();
        break;
      case AppBarMenu.changePassword:
        await _changePassword();
        break;
      case AppBarMenu.switchToPersonal:
        await _switchToPersonal();
        break;
      case AppBarMenu.switchToShared:
        await _switchToShared();
        break;
      case AppBarMenu.settings:
        await _openSettings();
        break;
    }
  }

  /// ダイアログで名前を選んで本人確認し、その人の自分の画面にする。
  ///
  /// 最初に選ばれている名前は、端末の持ち主、共有端末なら名前ボタンの選択。
  Future<void> _login() async {
    if (_userNames.isEmpty) {
      return;
    }

    final Object? result = await showDialog<Object?>(
        context: context,
        builder: (_) {
          return LoginDialog(
            selectedName: _attendanceService.deviceUser ?? _chooseName,
            userNames: _userNames,
            attendanceService: _attendanceService,
          );
        });

    if (result is! String || !mounted) {
      return;
    }

    setState(() {
      _loggedInName = result;
      _loggedInIsAdmin = _attendanceService.isSessionAdmin;
    });
  }

  /// ログアウトして全員の画面にする。本人確認のセッションも破棄する。
  /// 個人端末でも同じ。端末の登録は変えず、開き直すと持ち主の画面に戻る。
  void _logout() {
    _attendanceService.logout();
    setState(() {
      _loggedInName = null;
      _loggedInIsAdmin = false;
      _loggedOut = true;
    });
  }

  /// 管理者設定画面を開く。パスワードは求めず、サーバーが端末の持ち主か
  /// ログイン済みのセッションで管理者かを確認する。
  Future<void> _openSettings() async {
    final Map<String, dynamic> settings;
    try {
      settings = await _attendanceService.getAdminSettings();
    } catch (e) {
      if (mounted) {
        _handleError(e);
      }
      return;
    }

    if (!mounted) {
      return;
    }

    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (context) => SettingsPage(
                attendanceService: _attendanceService,
                initialSettings: settings)));
  }

  /// この端末を共有端末にする。パスワードは求めない（持ち主に権限があることが確認）。
  /// 個人の端末に戻すには、共有端末の「個人端末にする」でパスワードが要る。
  Future<void> _switchToShared() async {
    final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('共有端末モードにする'),
            content: const Text(
                'この端末を共有端末にします。個人の画面に戻すには、パスワードの入力が必要です。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('キャンセル'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('共有端末にする'),
              ),
            ],
          );
        });

    if (confirmed != true || !mounted) {
      return;
    }

    try {
      await _attendanceService.switchToSharedDevice();
    } catch (e) {
      if (mounted) {
        _handleError(e);
      }
      return;
    }

    if (!mounted) {
      return;
    }

    // 名義が共有になるので、個人の画面の状態を捨てて描き直す。覚えていたログインも消す。
    _attendanceService.logout();
    setState(() {
      _loggedInName = null;
      _loggedInIsAdmin = false;
      _loggedOut = false;
      _ownerIsAdmin = false;
      _ownerCanShare = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('共有端末に変更しました')),
    );
  }

  /// 共有端末を、名前とパスワードで確認した人の個人端末に戻す。
  Future<void> _switchToPersonal() async {
    if (_userNames.isEmpty) {
      return;
    }

    final bool? changed = await showDialog<bool>(
        context: context,
        builder: (_) {
          return PersonalDeviceDialog(
            attendanceService: _attendanceService,
            userNames: _userNames,
          );
        });

    if (changed != true || !mounted) {
      return;
    }

    // 名義が変わるので、個人の画面の状態を作り直す。覚えていたログインも消す。
    _attendanceService.logout();
    setState(() {
      _loggedInName = null;
      _loggedInIsAdmin = false;
      _loggedOut = false;
    });
    _loadOwnerRole();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${_attendanceService.deviceUser} の端末に変更しました'),
      ),
    );
  }

  Future<void> _changePassword() async {
    final bool? changed = await showDialog<bool>(
        context: context,
        builder: (_) {
          return ChangePasswordDialog(
            attendanceService: _attendanceService,
            userNames: _userNames,
            initialName: _attendanceService.deviceUser,
            // ログイン中（個人端末の持ち主を含む）は、変更する人が決まっているので選ばせない。
            fixedName: _viewName,
          );
        });

    if (changed != true || !mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('パスワードを変更しました')),
    );
  }

  /// 端末が失効していたら登録画面へ戻す。それ以外は通常のエラー表示。
  void _handleError(Object e) {
    if (e is GasException && e.isDeviceUnauthorized) {
      widget.onDeviceRevoked();
      return;
    }
    ErrorDialog.showErrorDialog(context, e);
  }

  Future<void> _deleteRow(AttendData data) async {
    try {
      setState(() {
        _isLoading = true;
      });
      debugPrint('delete row');
      String sheetId = _attendanceService.getSheetId(data.dateTime);
      String sheetName = _attendanceService.getSheetName(data.dateTime);
      data.status = Status.deleted;
      List<AttendData> result =
          await _attendanceService.updateById(sheetId, sheetName, data);
      if (!mounted) {
        return;
      }

      debugPrint('result = $result');

      setState(() {
        _isLoading = false;
        _updateDataRow(result);
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      _handleError(e);
    }
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
        context: context,
        initialDate: _selectedDate,
        locale: const Locale(Constants.locale),
        firstDate: DateTime(_selectedDate.year - 1),
        lastDate: DateTime(_selectedDate.year + 1));
    if (picked == null) {
      return;
    }

    _selectedDate = picked;

    setState(() {
      _updateDataRow([]);
    });

    _getByDateTime(picked);
  }

  Widget _clock(DateTime clock) {
    final DateFormat dateFormat =
        DateFormat('yyyy年MM月dd日(E) HH時mm分', Constants.locale);
    TextStyle? clockTextStyle = Theme.of(context).textTheme.headlineSmall;
    String clockString = dateFormat.format(clock);
    return Center(
      child: Text(clockString, style: clockTextStyle),
    );
  }

  /// 前日・当日・翌日を並べた日付の操作列。
  Widget _dateBar() {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dateStepButton(Icons.arrow_left, '前日のデータに更新', -1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: _dateButton(_selectedDate, _selectDate),
          ),
          _dateStepButton(Icons.arrow_right, '翌日のデータに更新', 1),
        ],
      ),
    );
  }

  /// 日付を [days] だけ動かす三角ボタン。
  ///
  /// 読み込み中は無効にする。連打すると複数の問い合わせが並行し、
  /// 応答の到着順によっては最後に押した日付と違う結果が残るため。
  Widget _dateStepButton(IconData icon, String tooltip, int days) {
    return Tooltip(
      message: tooltip,
      child: ElevatedButton(
        onPressed: _isLoading ? null : () => _shiftDate(days),
        style: ButtonStyle(
          padding: MaterialStateProperty.all<EdgeInsets>(EdgeInsets.zero),
          minimumSize: MaterialStateProperty.all<Size>(const Size(48, 36)),
        ),
        child: Icon(icon, size: 30),
      ),
    );
  }

  Widget _dateButton(DateTime date, VoidCallback onPressed) {
    // 曜日を日本語で出すためロケールを渡す。省略すると Mon のような英語表記になる。
    final DateFormat dateFormat = DateFormat('yyyy年MM月dd日(E)', Constants.locale);
    return ElevatedButton(
      //child: Text(_dateFormat.format(_selectedDate)),
      child: Text(dateFormat.format(date)),
      onPressed: () {
        onPressed();
      },
    );
  }

  /// 選択中の日付を [days] 日ずらして読み込み直す。
  ///
  /// DateTime のコンストラクタは桁あふれを繰り上げてくれるので、
  /// 月末・年末をまたいでも正しい日付になる。
  void _shiftDate(int days) {
    final DateTime next = DateTime(
        _selectedDate.year, _selectedDate.month, _selectedDate.day + days);

    _selectedDate = next;
    setState(() {
      _updateDataRow([]);
    });

    _getByDateTime(next);
  }

  void _onPickDate() {
    setState(() {
      _isLoading = true;
    });
  }

  Future<void> _onGetResults(List<AttendData> results) async {
    setState(() {
      _isLoading = false;
      _updateDataRow(results);
    });
    await Future.delayed(Constants.wait100Milliseconds);
    if (!mounted) {
      return;
    }

    setState(() {
      _scrollToEnd();
    });
  }

  void _onError(Object error) {
    setState(() {
      _isLoading = false;
    });
    // 以前はここで握り潰していたため、打刻が失敗しても画面に何も出なかった。
    _handleError(error);
  }

  /// その日の、有効な出勤の打刻。昼休憩の切り替えの対象。
  List<AttendData> get _clockIns => _dataList
      .where((AttendData d) =>
          d.type == AttendType.clockIn && d.status == Status.normal)
      .toList();

  /// その日の昼休憩の自動差し引きを外す／戻す。出勤の打刻の備考に印を付け外しして保存する。
  Future<void> _setLunchBreakSkipped(bool skipped) async {
    final List<AttendData> clockIns = _clockIns;
    if (clockIns.isEmpty || _isLoading) {
      return;
    }

    try {
      setState(() {
        _isLoading = true;
      });
      List<AttendData>? result;
      for (final AttendData clockIn in clockIns) {
        result = await _attendanceService.setLunchBreakSkipped(clockIn, skipped);
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _updateDataRow(result!);
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
      });
      _handleError(e);
    }
  }

  /// タイムカードから開いたその日の編集画面で、昼休憩の差し引きを日ごとに切り替える。
  Widget _lunchBreakSwitch() {
    final bool skipped =
        _clockIns.any((AttendData d) => isLunchBreakSkipped(d.remarks));

    return Padding(
        padding: Constants.allPadding,
        child: SwitchListTile(
          value: !skipped,
          onChanged: _isLoading ? null : (bool deduct) => _setLunchBreakSkipped(!deduct),
          title: const Text('昼休憩（1時間）を差し引く'),
          subtitle: const Text(
              '平日に11時台までに出勤し14時以降に退勤した日は、労働時間から1時間を引きます。昼休憩を取らなかった日はオフにします。'),
        ));
  }

  /// 個人端末でログアウト中に、打刻ボタンの代わりに出す大きなログインボタン。
  Widget _bigLoginButton() {
    return Padding(
        padding: Constants.allPadding,
        child: SizedBox(
            width: double.infinity,
            height: 64,
            child: ElevatedButton(
                onPressed: _isLoading ? null : _login,
                child: Text('ログイン',
                    style: TextStyle(
                        fontSize: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.fontSize)))));
  }

  Widget _nameButtons() {
    TextStyle? choiceTextStyle = Theme.of(context).textTheme.headlineSmall;
    return Column(children: [
      Wrap(
          spacing: 10,
          children:
              // _choiceChipList)]),
              List<ChoiceChip>.generate(_userNames.length, (int index) {
            return ChoiceChip(
              label: Text(_userNames[index], style: choiceTextStyle),
              selectedColor: Colors.yellow,
              selected: _choiceIndex == index,
              onSelected: (selected) {
                _choiceIndex = index;
                setState(() {});
              },
            );
          }))
    ]);
  }

  @override
  Widget build(BuildContext context) {
    DateTime now = DateTime.now();
    DateTime dateTime = DateTime(_selectedDate.year, _selectedDate.month,
        _selectedDate.day, now.hour, now.minute, now.second);

    return Scaffold(
        appBar: MyAppBar(
                title: widget.title,
                version: Constants.version,
                onMenuSelected: _onMenuSelected,
                loginLabel: widget.fixedName != null
                    ? null
                    : (_viewName == null ? 'ログイン' : 'ログアウト'),
                loggedIn: _viewName != null,
                userLabel: _viewName,
                showSwitchToPersonal:
                    !_isPersonalDevice && widget.fixedName == null,
                showSwitchToShared:
                    _isPersonalDevice && widget.fixedName == null && _ownerCanShare,
                showSettings: canOpenSettings(
                    viewName: _viewName,
                    loggedInName: _loggedInName,
                    ownerIsAdmin: _ownerIsAdmin,
                    loggedInIsAdmin: _loggedInIsAdmin))
            .appBar(context),
        body: SingleChildScrollView(
            child: Padding(
          padding: Constants.allPadding,
          child: Center(
              child: Column(children: [
            SizedBox(
                width: double.infinity,
                height: MediaQuery.of(context).size.height * 0.05,
                child: _clock(_clockDate)),
            SizedBox(
                width: double.infinity,
                height: MediaQuery.of(context).size.height * 0.05,
                child: _dateBar()),
            Padding(
                padding: Constants.topBottomPadding,
                child: SizedBox(
                    width: double.infinity,
                    height: MediaQuery.of(context).size.height * 0.5,
                    child: LayoutBuilder(
                        builder: (context, constraints) => DataTableView(
                            //horizontalLinkedControllers:
                            //    _horizontalLinkedControllers,
                            //verticalLinkedControllers:
                            //    _verticalLinkedControllers,
                            //bodyController: _bodyController,
                            firstHeaderCell: _createFirstHeaderCell(),
                            headers: _createHeaders(),
                            rows: _createRows(),
                            firstColumnWidth:
                                max(120, constraints.maxWidth * 0.25),
                            defaultsColumnWidth:
                                max(120, constraints.maxWidth * 0.25),
                            headerHeight: 60,
                            defaultsRowHeight: 60,
                            isLoading: _isLoading)))),
            //_buttons(),
            // 名前一覧の取得前は打刻対象が確定しないため操作ボタンを出さない。
            if (canShowLoginButton(
                deviceUser: _attendanceService.deviceUser, viewName: _viewName))
              _bigLoginButton()
            else if (canPunch(
                    deviceUser: _attendanceService.deviceUser,
                    viewName: _viewName) &&
                (_userNames.isNotEmpty || _viewName != null))
              CommandButtons(_attendanceService, _chooseName, dateTime,
                  dataList: _dataList,
                  enabled: !_isLoading,
                  onPickDate: _onPickDate,
                  onGetResults: _onGetResults,
                  onError: _onError,
                  onDeviceRevoked: widget.onDeviceRevoked),
            // タイムカードから開いた編集画面では、その日の昼休憩の差し引きを切り替えられる。
            if (widget.fixedName != null && _clockIns.isNotEmpty)
              _lunchBreakSwitch(),
            // 個人名義の端末、またはタイムカードから開いて打刻対象が
            // 固定されている場合は、選択ボタンは不要。
            // 個人端末のログアウト中は、打刻しないので名前ボタンも要らない
            // （ログインの名前はダイアログのドロップダウンで選ぶ）。
            if (_attendanceService.deviceUser == null &&
                widget.fixedName == null &&
                _loggedInName == null)
              Padding(padding: Constants.allPadding, child: _nameButtons())
          ])),
        )));
  }
}
