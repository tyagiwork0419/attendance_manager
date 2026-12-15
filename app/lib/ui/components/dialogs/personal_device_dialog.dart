import 'package:flutter/material.dart';

import '../../../services/attendance_service.dart';
import '../../../services/gas_client.dart';

/// 共有端末を、特定の人の個人端末に戻すダイアログ。
///
/// 名義のある端末はその人のタイムカードをパスワードなしで開けるため、
/// その人の名前とパスワードによる本人確認が要る。成功すると true で閉じる。
class PersonalDeviceDialog extends StatefulWidget {
  final AttendanceService attendanceService;
  final List<String> userNames;

  const PersonalDeviceDialog({
    super.key,
    required this.attendanceService,
    required this.userNames,
  });

  @override
  State<PersonalDeviceDialog> createState() => _PersonalDeviceDialogState();
}

class _PersonalDeviceDialogState extends State<PersonalDeviceDialog> {
  final TextEditingController _passwordController = TextEditingController();

  String? _selectedName;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedName = widget.userNames.isEmpty ? null : widget.userNames.first;
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || _selectedName == null) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final bool ok = await widget.attendanceService.updateDeviceOwner(
        _selectedName!,
        _passwordController.text,
        shared: false,
      );

      if (!mounted) {
        return;
      }

      if (ok) {
        Navigator.of(context).pop(true);
        return;
      }

      setState(() {
        _isSubmitting = false;
        _errorMessage = 'パスワードが違います';
      });
    } on GasException catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmitting = false;
        _errorMessage = '通信に失敗しました';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('個人端末にする'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_errorMessage!,
                      style: const TextStyle(color: Colors.red)),
                ),
              DropdownButtonFormField<String>(
                value: _selectedName,
                decoration: const InputDecoration(labelText: 'この端末の持ち主'),
                items: widget.userNames
                    .map((name) =>
                        DropdownMenuItem(value: name, child: Text(name)))
                    .toList(),
                onChanged: _isSubmitting
                    ? null
                    : (value) => setState(() => _selectedName = value),
              ),
              TextField(
                controller: _passwordController,
                obscureText: true,
                enabled: !_isSubmitting,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'パスワード'),
                maxLines: 1,
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        ElevatedButton(
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('個人端末にする'),
        ),
        ElevatedButton(
          onPressed:
              _isSubmitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('キャンセル'),
        ),
      ],
    );
  }
}
