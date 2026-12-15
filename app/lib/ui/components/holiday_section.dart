import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/attendance_service.dart';
import '../../services/gas_client.dart';

/// 設定画面の「休日（年間休日リスト）」。
///
/// 日本の祝日は年のはじめに自動で入る。ゴールデンウィーク・お盆・年末年始などの
/// 会社の休日は、ここで任意のタイミングで追加・削除する。管理者のみ
/// （設定画面を開いている時点で管理者の確認済み）。
class HolidaySection extends StatefulWidget {
  final AttendanceService attendanceService;

  /// 最初に表示する年。省略すると今年。
  final int? initialYear;

  /// 選べる年。省略すると、データのある年と今年・来年。
  final List<int>? years;

  /// 休日を変えたとき（追加・削除・取り込み直し）に呼ぶ。
  final VoidCallback? onChanged;

  const HolidaySection({
    super.key,
    required this.attendanceService,
    this.initialYear,
    this.years,
    this.onChanged,
  });

  @override
  State<HolidaySection> createState() => _HolidaySectionState();
}

class _HolidaySectionState extends State<HolidaySection> {
  static final DateFormat _ymd = DateFormat('yyyy/MM/dd');
  static final DateFormat _shortDay = DateFormat('MM/dd(E)', 'ja');

  final TextEditingController _nameController = TextEditingController();

  late int _year;
  late List<int> _years;
  List<Map<String, dynamic>>? _holidays;
  DateTime? _start;
  DateTime? _end;
  bool _busy = false;
  String? _errorMessage;
  String? _formError;

  @override
  void initState() {
    super.initState();
    final int thisYear = DateTime.now().year;
    _year = widget.initialYear ?? thisYear;
    _years = _mergeYears(widget.years ?? [], [thisYear, thisYear + 1, _year]);
    _load();
    if (widget.years == null) {
      _loadYears();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  List<int> _mergeYears(List<int> a, List<int> b) {
    return {...a, ...b}.toList()..sort();
  }

  /// データのある年も選べるようにする。取れなくても今年・来年は選べる。
  Future<void> _loadYears() async {
    try {
      final List<int> available =
          await widget.attendanceService.getAvailableYears();
      if (!mounted) {
        return;
      }
      setState(() => _years = _mergeYears(_years, available));
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() {
      _holidays = null;
      _errorMessage = null;
    });
    try {
      final List<Map<String, dynamic>> list =
          await widget.attendanceService.getHolidayList(_year);
      if (!mounted) {
        return;
      }
      setState(() => _holidays = list);
    } on GasException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('休日の一覧を取得できませんでした');
    }
  }

  void _showError(String message) {
    if (!mounted) {
      return;
    }
    setState(() {
      _holidays ??= [];
      _errorMessage = message;
    });
  }

  /// 通信を伴う操作の共通処理。成功したら一覧を取り直し、休日を変えたことを知らせる。
  Future<void> _run(Future<String?> Function() action) async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _errorMessage = null;
    });
    try {
      final String? message = await action();
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      widget.onChanged?.call();
      await _load();
      if (message != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } on GasException catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      _showError(e.message);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      _showError('通信に失敗しました');
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final DateTime initial = (isStart ? _start : _end) ??
        _start ??
        DateTime(_year, DateTime.now().month, DateTime.now().day);
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(_years.first, 1, 1),
      lastDate: DateTime(_years.last + 1, 12, 31),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      if (isStart) {
        _start = picked;
      } else {
        _end = picked;
      }
      _formError = null;
    });
  }

  Future<void> _add() async {
    final String name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _formError = '名前を入力してください');
      return;
    }
    final DateTime? start = _start;
    if (start == null) {
      setState(() => _formError = '開始日を選んでください');
      return;
    }
    final DateTime? end = _end;
    if (end != null && end.isBefore(start)) {
      setState(() => _formError = '終了日は開始日以降にしてください');
      return;
    }
    setState(() => _formError = null);

    await _run(() async {
      final int added = await widget.attendanceService.addCompanyHolidays(
        startDate: _ymd.format(start),
        endDate: end == null ? null : _ymd.format(end),
        name: name,
      );
      if (mounted) {
        setState(() {
          _nameController.clear();
          _start = null;
          _end = null;
          // 追加した年を表示する。
          if (start.year != _year) {
            _year = start.year;
            _years = _mergeYears(_years, [_year]);
          }
        });
      }
      return added == 0 ? '追加する休日はありませんでした（すでに登録済み）' : '$added日を追加しました';
    });
  }

  Future<void> _delete(Map<String, dynamic> holiday) async {
    await _run(() async {
      await widget.attendanceService
          .deleteHoliday(holiday['date'] as String, holiday['kind'] as String);
      return null;
    });
  }

  Future<void> _import() async {
    await _run(() async {
      final int added =
          await widget.attendanceService.importNationalHolidays(_year);
      return added == 0 ? '足りない祝日はありませんでした' : '祝日を$added日取り込みました';
    });
  }

  Widget _row(Map<String, dynamic> holiday) {
    final DateTime date = DateFormat('yyyy/MM/dd').parse(holiday['date'] as String);
    final bool isNational = holiday['kind'] == 'national';
    final String name = holiday['name'] as String;

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: SizedBox(
          width: 90,
          child: Text(_shortDay.format(date),
              style: TextStyle(color: isNational ? Colors.red : null))),
      title: Text(name),
      subtitle: Text(isNational ? '祝日' : '会社'),
      trailing: IconButton(
        icon: const Icon(Icons.delete_outline),
        tooltip: '$nameを削除',
        onPressed: _busy ? null : () => _delete(holiday),
      ),
    );
  }

  Widget _dateButton(String label, DateTime? value, bool isStart) {
    return OutlinedButton(
      onPressed: _busy ? null : () => _pickDate(isStart: isStart),
      child: Text(value == null ? label : '$label ${_ymd.format(value)}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>>? holidays = _holidays;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 16, bottom: 4),
          child: Text('休日（年間休日リスト）',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        const Text(
            '日本の祝日は年のはじめに自動で入ります。ゴールデンウィーク・お盆・年末年始などの会社の休日は、ここで追加します。',
            style: TextStyle(fontSize: 12)),
        Row(children: [
          const Text('年: '),
          DropdownButton<int>(
            value: _year,
            items: [
              for (final int y in _years)
                DropdownMenuItem(value: y, child: Text('$y年')),
            ],
            onChanged: _busy
                ? null
                : (int? y) {
                    if (y == null || y == _year) {
                      return;
                    }
                    setState(() => _year = y);
                    _load();
                  },
          ),
        ]),
        if (_errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child:
                Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
          ),
        if (holidays == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (holidays.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('この年の休日はまだありません'),
          )
        else
          for (final Map<String, dynamic> h in holidays) _row(h),
        const Divider(),
        const Text('会社の休日を追加', style: TextStyle(fontWeight: FontWeight.bold)),
        Wrap(spacing: 8, children: [
          _dateButton('開始日', _start, true),
          _dateButton('終了日（省略可）', _end, false),
          if (_end != null)
            TextButton(
              onPressed: _busy ? null : () => setState(() => _end = null),
              child: const Text('終了日を消す'),
            ),
        ]),
        TextField(
          controller: _nameController,
          enabled: !_busy,
          decoration: const InputDecoration(
              labelText: '名前', hintText: '例: ゴールデンウィーク'),
          maxLength: 50,
          onChanged: (_) => setState(() => _formError = null),
        ),
        if (_formError != null)
          Text(_formError!, style: const TextStyle(color: Colors.red)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: ElevatedButton(
            onPressed: _busy ? null : _add,
            child: const Text('休日に追加'),
          ),
        ),
        OutlinedButton(
          onPressed: _busy ? null : _import,
          child: const Text('この年の祝日を取り込み直す'),
        ),
      ],
    );
  }
}
