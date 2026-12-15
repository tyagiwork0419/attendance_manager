import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/gas_client.dart';

/// 設定画面の「共有端末の権限」。
///
/// 権限があるユーザーは、端末を共有端末として登録・切り替えできる。
/// 付与・解除は管理者のみ（設定画面を開いている時点で管理者の確認済み）。
/// 管理者は常に権限があるので、スイッチは出さない。
class SharedDevicePermissionSection extends StatefulWidget {
  final AttendanceService attendanceService;
  final String adminName;
  final String adminPassword;

  const SharedDevicePermissionSection({
    super.key,
    required this.attendanceService,
    required this.adminName,
    required this.adminPassword,
  });

  @override
  State<SharedDevicePermissionSection> createState() =>
      _SharedDevicePermissionSectionState();
}

class _SharedDevicePermissionSectionState
    extends State<SharedDevicePermissionSection> {
  List<Map<String, dynamic>>? _permissions;
  final Set<String> _updating = {};
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final List<Map<String, dynamic>> result = await widget.attendanceService
          .getSharedDevicePermissions(widget.adminName, widget.adminPassword);
      if (!mounted) {
        return;
      }
      setState(() => _permissions = result);
    } on GasException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('権限の一覧を取得できませんでした');
    }
  }

  void _showError(String message) {
    if (!mounted) {
      return;
    }
    setState(() => _errorMessage = message);
  }

  Future<void> _toggle(Map<String, dynamic> user, bool allowed) async {
    final String name = user['name'] as String;
    if (_updating.contains(name)) {
      return;
    }

    setState(() {
      _updating.add(name);
      _errorMessage = null;
    });

    try {
      await widget.attendanceService.setSharedDevicePermission(
          widget.adminName, widget.adminPassword, name, allowed);
      if (!mounted) {
        return;
      }
      setState(() {
        user['canShare'] = allowed;
        _updating.remove(name);
      });
    } on GasException catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _updating.remove(name));
      _showError(e.message);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _updating.remove(name));
      _showError('権限を変更できませんでした');
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>>? permissions = _permissions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 16, bottom: 4),
          child: Text('共有端末の権限',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        const Text('権限があると、その人も端末を共有端末として登録・切り替えできます。',
            style: TextStyle(fontSize: 12)),
        if (_errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child:
                Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
          ),
        if (permissions == null && _errorMessage == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        if (permissions != null)
          for (final Map<String, dynamic> user in permissions)
            if (user['isAdmin'] == true)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(user['name'] as String),
                trailing: const Text('管理者（常に可）'),
              )
            else
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(user['name'] as String),
                value: user['canShare'] == true,
                onChanged: _updating.contains(user['name'])
                    ? null
                    : (bool allowed) => _toggle(user, allowed),
              ),
      ],
    );
  }
}
