import 'package:flutter/material.dart';

import '../../../services/attendance_service.dart';
import '../../../services/gas_client.dart';

/// パスワード照合は GAS 側で行う。クライアントは正解のパスワードを持たない。
///
/// [userNames] を渡すと、名前をドロップダウンで選べる（最初は [selectedName]）。
/// その場合、成功すると選んだ名前を返す。渡さなければ [selectedName] 固定で、
/// 成功すると true を返す。キャンセルは null。
class LoginDialog extends StatefulWidget {
  final String selectedName;
  final List<String>? userNames;
  final AttendanceService attendanceService;

  const LoginDialog({
    super.key,
    required this.selectedName,
    this.userNames,
    required this.attendanceService,
  });

  @override
  State<LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<LoginDialog> {
  final TextStyle _errorStyle = const TextStyle(color: Colors.red);
  final TextEditingController _controller = TextEditingController();

  late String _name;
  String? _errorMessage;
  bool _isVerifying = false;

  bool get _canChooseName => (widget.userNames ?? const []).isNotEmpty;

  @override
  void initState() {
    super.initState();
    // DropdownButtonFormField は items に無い値を渡すとアサーションで落ちる。
    // 一覧に無い名前（シートから消えた人など）が来たら先頭にする。
    final List<String> names = widget.userNames ?? const [];
    _name = (names.isEmpty || names.contains(widget.selectedName))
        ? widget.selectedName
        : names.first;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isVerifying) {
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    try {
      final bool result = await widget.attendanceService.login(
        _name,
        _controller.text,
      );

      if (!mounted) {
        return;
      }

      if (result) {
        Navigator.of(context).pop(_canChooseName ? _name : true);
        return;
      }

      setState(() {
        _isVerifying = false;
        _errorMessage = 'パスワードが違います';
      });
    } on GasException catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isVerifying = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isVerifying = false;
        _errorMessage = '通信に失敗しました';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
        title: const Text('パスワードを入力してください'),
        content: SizedBox(
            height: _canChooseName ? 130 : 100,
            child:
                Column(mainAxisAlignment: MainAxisAlignment.start, children: [
              if (_errorMessage != null)
                Text(_errorMessage!, style: _errorStyle),
              if (_canChooseName)
                SizedBox(
                    width: 300,
                    child: DropdownButtonFormField<String>(
                      value: _name,
                      decoration: const InputDecoration(labelText: '名前'),
                      items: [
                        for (final String name in widget.userNames!)
                          DropdownMenuItem<String>(
                              value: name, child: Text(name)),
                      ],
                      onChanged: _isVerifying
                          ? null
                          : (String? name) =>
                              setState(() => _name = name ?? _name),
                    ))
              else
                Row(children: [const Text('名前: '), Text(_name)]),
              SizedBox(
                  width: 300,
                  height: 50,
                  child: TextField(
                    controller: _controller,
                    keyboardType: TextInputType.visiblePassword,
                    obscureText: true,
                    enabled: !_isVerifying,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'パスワード'),
                    maxLines: 1,
                    onSubmitted: (_) => _submit(),
                  ))
            ])),
        actions: [
          ElevatedButton(
            onPressed: _isVerifying ? null : _submit,
            child: _isVerifying
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('決定'),
          ),
          ElevatedButton(
              onPressed: _isVerifying
                  ? null
                  : () {
                      Navigator.of(context).pop(null);
                    },
              child: const Text('キャンセル')),
        ]);
  }
}
