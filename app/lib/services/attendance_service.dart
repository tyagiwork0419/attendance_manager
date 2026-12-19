import 'dart:convert';
import 'package:flutter/cupertino.dart';

import '../application/constants.dart';
import '../models/calendar.dart';
import '../models/monthly_timecard.dart';
import 'gas_client.dart';
import '../models/attend_data.dart';
import '../models/lunch_break.dart';

class AttendanceService {
  final GasClient _gasClient;

  final Calendar _calendar = Calendar();

  bool initialized = false;

  /// サーバー側の設定。管理者設定画面で変更できる値。
  ///
  /// 取得できるまでは [Constants] の既定値を使う。祝日カレンダーと同じく、
  /// 取れなくても打刻自体は妨げない。
  double _standardWorkHoursPerDay = Constants.standardWorkHoursPerDay;
  double get standardWorkHoursPerDay => _standardWorkHoursPerDay;

  //String accessToken = '';

  AttendanceService(this._gasClient);

  bool get isAuthenticated => _gasClient.isAuthenticated;

  bool get isDeviceRegistered => _gasClient.isDeviceRegistered;

  /// この端末の名義。共有端末なら null。
  String? get deviceUser => _gasClient.deviceUser;

  /// この端末を登録する。パスワードが違う場合は false を返す。
  Future<bool> registerDevice(
    String name,
    String password, {
    required String label,
    required bool shared,
  }) {
    return _gasClient.registerDevice(name, password,
        label: label, shared: shared);
  }

  void clearDevice() {
    _gasClient.clearDevice();
  }

  /// この端末を共有端末にするか、特定の人の端末にするかを切り替える。
  /// パスワードが違う場合は false を返す。
  Future<bool> updateDeviceOwner(
    String name,
    String password, {
    required bool shared,
  }) {
    return _gasClient.updateDeviceOwner(name, password, shared: shared);
  }

  /// パスワードを変更する。失敗時は [GasException] を投げる。
  Future<void> changePassword(
    String name, {
    required String currentPassword,
    required String newPassword,
  }) {
    return _gasClient.changePassword(name,
        currentPassword: currentPassword, newPassword: newPassword);
  }

  /// ログイン画面に表示する名前の一覧。GAS 側から取得する。
  Future<List<String>> getUserNames() {
    return _gasClient.getUserNames();
  }

  /// パスワード照合は GAS 側で行う。違う場合は false を返す。
  Future<bool> login(String name, String password) {
    return _gasClient.login(name, password);
  }

  void logout() {
    _gasClient.clearSession();
  }

  /// 覚えていたログインがあれば戻し、その人の名前を返す（無ければ null）。起動時に一度呼ぶ。
  String? restoreLogin() {
    return _gasClient.restoreLogin();
  }

  /// 本人確認したユーザーが管理者か（直近の [login] の結果）。
  bool get isSessionAdmin => _gasClient.isSessionAdmin;

  /// この端末の持ち主と、その人が管理者かどうか。
  Future<Map<String, dynamic>> getDeviceInfo() {
    return _gasClient.getDeviceInfo();
  }

  String getSheetId(DateTime dateTime) {
    return '${dateTime.year}年';
  }

  String getSheetName(DateTime dateTime) {
    return '${dateTime.month}月';
  }

  Future<List<AttendData>> setAttendData(
      String fileName, String sheetName, AttendData data) async {
    debugPrint('setClock');
    Map<String, dynamic> jsonObj = data.toJson();
    Map<String, Object> parameters = {
      'fileName': fileName,
      'sheetName': sheetName,
      'postData': jsonObj,
    };
    debugPrint(parameters.toString());

    var jsonResult = await _gasClient.post('insertRows', parameters);
    List<dynamic> jsonObject = json.decode(jsonResult);
    var result = _parseAttendDataFromJson(jsonObject);
    return result;
  }

  Future<List<AttendData>> getByDateTime(
      String fileName, String sheetName, DateTime dateTime) async {
    debugPrint('getByDateTime');
    Map<String, Object> parameters = {
      'fileName': fileName,
      'sheetName': sheetName,
      'dateTime': AttendData.dateTimeFormat.format(dateTime)
    };

    var jsonResult = await _gasClient.post('selectByDate', parameters);
    List<dynamic> jsonObj = json.decode(jsonResult);

    var result = _parseAttendDataFromJson(jsonObj);
    return result;
  }

  Future<List<AttendData>> getByName(
      String fileName, String sheetName, String name) async {
    debugPrint('getByName');
    Map<String, Object> parameters = {
      'fileName': fileName,
      'sheetName': sheetName,
      'name': name,
    };

    var jsonResult = await _gasClient.post('selectByName', parameters);
    List<dynamic> jsonObj = json.decode(jsonResult);

    var result = _parseAttendDataFromJson(jsonObj);

    result.sort((a, b) {
      return a.dateTime.compareTo(b.dateTime);
    });
    return result;
  }

  /// データのある年の一覧。昇順。
  ///
  /// ほとんど変わらないうえ画面をまたいで使うので、一度取ったら覚えておく。
  List<int>? _availableYears;

  Future<List<int>> getAvailableYears() async {
    final List<int>? cached = _availableYears;
    if (cached != null) {
      return cached;
    }

    debugPrint('listYears');
    var jsonResult = await _gasClient.post('listYears', {});
    List<dynamic> jsonObj = json.decode(jsonResult);

    final List<int> years =
        jsonObj.map((dynamic e) => (e as num).toInt()).toList()..sort();

    _availableYears = years;
    return years;
  }

  /// 1年分をまとめて取得する。集計ページ用。
  ///
  /// 月ごとに呼ぶと往復が12回になるため、GAS 側でまとめてもらう。
  Future<List<AttendData>> getByNameForYear(
      String fileName, String name) async {
    debugPrint('getByNameForYear');
    Map<String, Object> parameters = {
      'fileName': fileName,
      'name': name,
    };

    var jsonResult = await _gasClient.post('selectByNameForYear', parameters);
    List<dynamic> jsonObj = json.decode(jsonResult);

    var result = _parseAttendDataFromJson(jsonObj);

    // 出退勤の対応付けは並び順に依存するので、月をまたいでも時系列に整える。
    result.sort((a, b) {
      return a.dateTime.compareTo(b.dateTime);
    });
    return result;
  }

  Future<List<AttendData>> updateById(
      String fileName, String sheetName, AttendData data) async {
    debugPrint('updateById');
    Map<String, Object> parameters = {
      'fileName': fileName,
      'sheetName': sheetName,
      'postData': data.toJson()
    };
    debugPrint(parameters.toString());

    var jsonResult = await _gasClient.post('updateById', parameters);
    List<dynamic> jsonObj = json.decode(jsonResult);
    var result = _parseAttendDataFromJson(jsonObj);
    return result;
  }

  /// その日の昼休憩の自動差し引きを外す（[skipped] が true）／戻す（false）。
  ///
  /// 出勤の打刻の備考に「昼休憩なし」の印を付け外しして保存し、その日の全データを返す。
  /// 渡した [clockIn] は変更しない。
  Future<List<AttendData>> setLunchBreakSkipped(
      AttendData clockIn, bool skipped) {
    final AttendData updated = AttendData(
        clockIn.name, clockIn.type, clockIn.dateTime,
        status: clockIn.status,
        remarks: withLunchBreakSkipped(clockIn.remarks, skipped))
      ..id = clockIn.id;
    return updateById(
        getSheetId(clockIn.dateTime), getSheetName(clockIn.dateTime), updated);
  }

  Future<void> getEvents() async {
    debugPrint('getEvents');
    Map<String, Object> parameters = {};

    var jsonResult = await _gasClient.post(
      'getEvents',
      parameters,
    );

    debugPrint('result = $jsonResult');

    List<dynamic> jsonObj = json.decode(jsonResult);

    var events = _parseCalendarEventFromJson(jsonObj);

    _calendar.setEvents(events);
    initialized = true;
  }

  /// サーバー側の設定を読む。登録済み端末であれば誰でも呼べる。
  Future<Map<String, dynamic>> getSettings() async {
    var jsonResult = await _gasClient.post('getSettings', {});
    return json.decode(jsonResult) as Map<String, dynamic>;
  }

  /// 起動時に設定を読み込み、[standardWorkHoursPerDay] に反映する。
  ///
  /// 集計の残業計算に使うため先読みしておく。失敗しても打刻はできるので
  /// 画面は止めない（祝日カレンダーの先読みと同じ考え方）。
  Future<void> primeSettings() async {
    final Map<String, dynamic> settings = await getSettings();
    final dynamic hours = settings['standardWorkHoursPerDay'];
    if (hours is num) {
      _standardWorkHoursPerDay = hours.toDouble();
    }
  }

  /// 管理者設定画面を開く。管理者でなければ [GasException] を投げる。
  Future<Map<String, dynamic>> getAdminSettings() {
    return _gasClient.getAdminSettings();
  }

  /// 招待文用に、対象ユーザーの名前と今のパスワードを取得する。
  /// 管理者でなければ [GasException] を投げる。
  Future<Map<String, dynamic>> getInviteCredentials(String target) {
    return _gasClient.getInviteCredentials(target);
  }

  /// 共有端末の権限の一覧。管理者でなければ [GasException] を投げる。
  Future<List<Map<String, dynamic>>> getSharedDevicePermissions() {
    return _gasClient.getSharedDevicePermissions();
  }

  /// 共有端末の権限を付与・解除する。管理者でなければ [GasException] を投げる。
  Future<Map<String, dynamic>> setSharedDevicePermission(
    String target,
    bool allowed,
  ) {
    return _gasClient.setSharedDevicePermission(target, allowed);
  }

  /// その年の休日の一覧。管理者でなければ [GasException] を投げる。
  Future<List<Map<String, dynamic>>> getHolidayList(int year) {
    return _gasClient.getHolidayList(year);
  }

  /// 会社の休日を追加する（終了日を渡すと、その範囲の各日）。追加した件数を返す。
  Future<int> addCompanyHolidays({
    required String startDate,
    String? endDate,
    required String name,
  }) {
    return _gasClient.addCompanyHolidays(
        startDate: startDate, endDate: endDate, name: name);
  }

  /// 休日を1件削除する。
  Future<bool> deleteHoliday(String date, String kind) {
    return _gasClient.deleteHoliday(date, kind);
  }

  /// その年の日本の祝日を内閣府のデータから取り込み直す。足した件数を返す。
  Future<int> importNationalHolidays(int year) {
    return _gasClient.importNationalHolidays(year);
  }

  /// 設定を保存する。管理者でなければ [GasException] を投げる。
  Future<Map<String, dynamic>> updateSettings(
    Map<String, dynamic> settings,
  ) async {
    final Map<String, dynamic> saved = await _gasClient.updateSettings(settings);
    final dynamic hours = saved['standardWorkHoursPerDay'];
    if (hours is num) {
      _standardWorkHoursPerDay = hours.toDouble();
    }
    return saved;
  }

  /// この端末を共有端末にする。持ち主に権限がなければ [GasException] を投げる。
  Future<void> switchToSharedDevice() {
    return _gasClient.switchToSharedDevice();
  }

  MonthlyTimecard createMonthlyTimecard(
      String name, int year, int month, List<AttendData> dataList) {
    debugPrint('createMonthlyTimecard');
    MonthlyTimecard monthlyTimecard =
        MonthlyTimecard.create(name, year, month, dataList, _calendar);
    //MonthlyTimecard monthlyTimecard = dataMap[month]!;
    return monthlyTimecard;
  }

  List<AttendData> _parseAttendDataFromJson(List<dynamic> jsonObj) {
    //List<dynamic> jsonObj = json.decode(jsonResult);

    List<AttendData> result = [];

    for (int i = 0; i < jsonObj.length; ++i) {
      var data = jsonObj[i];
      var attendData = AttendData.fromJson(data);
      result.add(attendData);
    }
    return result;
  }

  List<CalendarEvent> _parseCalendarEventFromJson(List<dynamic> events) {
    List<CalendarEvent> result = [];
    for (int i = 0; i < events.length; ++i) {
      Map<String, dynamic> event = events[i];
      CalendarEvent calendarEvent = CalendarEvent.fromJson(event);
      result.add(calendarEvent);
    }

    return result;
  }
}
