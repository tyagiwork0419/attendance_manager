import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../application/constants.dart';
import '../../models/invite_message.dart';
import '../../services/attendance_service.dart';
import '../../services/gas_client.dart';

/// 設定画面の「招待」。招待文を作り、LINE の共有画面で送る。
///
/// 管理者の名前とパスワードは設定画面が持っているものを使う。
/// サーバーは何も書き換えず、対象者の今のパスワードを返すだけ。
class InviteSection extends StatefulWidget {
  final AttendanceService attendanceService;
  final String adminName;
  final String adminPassword;

  const InviteSection({
    super.key,
    required this.attendanceService,
    required this.adminName,
    required this.adminPassword,
  });

  @override
  State<InviteSection> createState() => _InviteSectionState();
}

class _InviteSectionState extends State<InviteSection> {
  List<String> _userNames = [];
  String? _selectedName;
  bool _isWorking = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadUserNames();
  }

  Future<void> _loadUserNames() async {
    try {
      final List<String> names = await widget.attendanceService.getUserNames();
      if (!mounted) {
        return;
      }
      setState(() {
        _userNames = names;
        _selectedName = names.isEmpty ? null : names.first;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _errorMessage = '名前の取得に失敗しました');
    }
  }

  Future<void> _createMessage() async {
    final String? target = _selectedName;
    if (_isWorking || target == null) {
      return;
    }

    setState(() {
      _isWorking = true;
      _errorMessage = null;
    });

    try {
      final Map<String, dynamic> credentials =
          await widget.attendanceService.getInviteCredentials(
        widget.adminName,
        widget.adminPassword,
        target,
      );
      if (!mounted) {
        return;
      }

      final String message = buildInviteMessage(
        appUrl: appUrlFrom(Uri.base),
        name: credentials['user'] as String,
        password: credentials['password'] as String,
      );

      setState(() => _isWorking = false);
      await _showMessageDialog(message);
    } on GasException catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isWorking = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isWorking = false;
        _errorMessage = '通信に失敗しました';
      });
    }
  }

  Future<void> _showMessageDialog(String message) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('招待文'),
          content: SingleChildScrollView(child: SelectableText(message)),
          actions: [
            TextButton(
              onPressed: () async {
                final ScaffoldMessengerState messenger =
                    ScaffoldMessenger.of(dialogContext);
                await Clipboard.setData(ClipboardData(text: message));
                messenger.showSnackBar(
                  const SnackBar(content: Text('コピーしました')),
                );
              },
              child: const Text('コピー'),
            ),
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse(buildLineShareUrl(message)),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text('LINEで送る'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('閉じる'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 16, bottom: 4),
          child: Text('招待', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        if (_errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child:
                Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
          ),
        Padding(
          padding: Constants.topBottomPadding,
          child: DropdownButtonFormField<String>(
            value: _selectedName,
            decoration: const InputDecoration(
              labelText: '招待する人',
              helperText: '今のパスワードが招待文に入ります。送り先を間違えないでください',
            ),
            items: [
              for (final String name in _userNames)
                DropdownMenuItem<String>(value: name, child: Text(name)),
            ],
            onChanged: _isWorking
                ? null
                : (String? name) => setState(() => _selectedName = name),
          ),
        ),
        SizedBox(
          height: 44,
          child: OutlinedButton(
            onPressed: _isWorking || _selectedName == null ? null : _createMessage,
            child: _isWorking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('招待文を作る'),
          ),
        ),
      ],
    );
  }
}
