import 'package:flutter/material.dart';

import '../../../../assignment/domain/entities/manager_assignment.dart';
import '../../../../auth/domain/entities/auth_user.dart';
import '../../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../../room/presentation/widgets/room_ui.dart';
import '../../../dashboard/domain/entities/manager_access.dart';
import '../../../dashboard/presentation/widgets/manager_shell_widgets.dart';

class ManagerAccountPage extends StatelessWidget {
  const ManagerAccountPage({
    required this.user,
    required this.access,
    required this.onSignOut,
    required this.onUpdateProfile,
    required this.onChangePassword,
    super.key,
  });

  final AuthUser user;
  final ManagerAccess access;
  final VoidCallback onSignOut;
  final Future<void> Function(String fullName, String phone) onUpdateProfile;
  final Future<void> Function(String currentPassword, String newPassword)
  onChangePassword;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final assignment = access.assignment;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Tài khoản'),
      bottomNavigationBar: const ManagerBottomNavigation(selectedIndex: 3),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          Center(child: RenterAvatar(name: assignment.fullName, size: 84)),
          const SizedBox(height: 12),
          Text(
            assignment.fullName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: palette.text,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: OwnerPill(label: 'Quản lý viên', color: palette.blue),
          ),
          const SizedBox(height: 18),
          const RenterGroupTitle(
            icon: Icons.person_outline_rounded,
            title: 'Thông tin',
          ),
          RenterInfoGroup(
            rows: [
              RenterInfoRow(
                icon: Icons.badge_outlined,
                label: 'Tên đăng nhập',
                value: user.username,
              ),
              RenterInfoRow(
                icon: Icons.mail_outline_rounded,
                label: 'Email',
                value: assignment.email,
              ),
              RenterInfoRow(
                icon: Icons.phone_outlined,
                label: 'Điện thoại',
                value: assignment.phone,
              ),
              RenterInfoRow(
                icon: Icons.home_work_outlined,
                label: 'Nhà trọ phụ trách',
                value: access.propertyName,
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _changePassword(context),
            icon: const Icon(Icons.lock_outline_rounded),
            label: const Text('Đổi mật khẩu'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _editProfile(context),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Cập nhật thông tin cá nhân'),
          ),
          const SizedBox(height: 18),
          const RenterGroupTitle(
            icon: Icons.admin_panel_settings_outlined,
            title: 'Quyền được cấp',
          ),
          RenterInfoGroup(
            rows: [
              for (final permission in ManagerPermission.values)
                RenterInfoRow(
                  icon: access.can(permission)
                      ? Icons.check_circle_outline_rounded
                      : Icons.block_rounded,
                  label: permission.title,
                  value: access.can(permission) ? 'Được phép' : 'Không có',
                  valueColor: access.can(permission)
                      ? palette.green
                      : palette.muted,
                ),
            ],
          ),
          const SizedBox(height: 22),
          OutlinedButton.icon(
            onPressed: onSignOut,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Đăng xuất'),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.red,
              side: BorderSide(color: palette.red),
              minimumSize: const Size.fromHeight(50),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editProfile(BuildContext context) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _EditManagerProfileDialog(
        fullName: access.assignment.fullName,
        phone: access.assignment.phone,
      ),
    );
    if (result == null || !context.mounted) return;
    try {
      await onUpdateProfile(result.$1, result.$2);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã cập nhật thông tin tài khoản.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Không thể cập nhật: $error')));
    }
  }

  Future<void> _changePassword(BuildContext context) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _ChangeManagerPasswordDialog(),
    );
    if (result == null || !context.mounted) return;
    try {
      await onChangePassword(result.$1, result.$2);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã đổi mật khẩu.')));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Không thể đổi mật khẩu: $error')));
    }
  }
}

class _ChangeManagerPasswordDialog extends StatefulWidget {
  const _ChangeManagerPasswordDialog();

  @override
  State<_ChangeManagerPasswordDialog> createState() =>
      _ChangeManagerPasswordDialogState();
}

class _ChangeManagerPasswordDialogState
    extends State<_ChangeManagerPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Đổi mật khẩu'),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _passwordField(_current, 'Mật khẩu hiện tại'),
            _passwordField(
              _next,
              'Mật khẩu mới',
              validator: (value) => (value?.length ?? 0) < 8
                  ? 'Mật khẩu mới cần ít nhất 8 ký tự.'
                  : null,
            ),
            _passwordField(
              _confirm,
              'Nhập lại mật khẩu mới',
              validator: (value) =>
                  value != _next.text ? 'Mật khẩu xác nhận không khớp.' : null,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.of(context).pop((_current.text, _next.text));
        },
        child: const Text('Cập nhật'),
      ),
    ],
  );

  Widget _passwordField(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
  }) => TextFormField(
    controller: controller,
    obscureText: true,
    decoration: InputDecoration(labelText: label),
    validator:
        validator ??
        (value) => (value?.isEmpty ?? true) ? 'Không được để trống.' : null,
  );
}

class _EditManagerProfileDialog extends StatefulWidget {
  const _EditManagerProfileDialog({
    required this.fullName,
    required this.phone,
  });

  final String fullName;
  final String phone;

  @override
  State<_EditManagerProfileDialog> createState() =>
      _EditManagerProfileDialogState();
}

class _EditManagerProfileDialogState extends State<_EditManagerProfileDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.fullName);
    _phoneController = TextEditingController(text: widget.phone);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Thông tin cá nhân'),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Họ và tên'),
            validator: (value) => (value?.trim().length ?? 0) < 2
                ? 'Nhập họ và tên hợp lệ.'
                : null,
          ),
          TextFormField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Số điện thoại (không bắt buộc)',
            ),
            validator: (value) {
              final phone = (value ?? '').replaceAll(RegExp(r'\s'), '');
              return phone.isEmpty || RegExp(r'^0\d{9}$').hasMatch(phone)
                  ? null
                  : 'Số điện thoại gồm 10 chữ số, bắt đầu bằng 0.';
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.of(context).pop((
            _nameController.text.trim(),
            _phoneController.text.replaceAll(RegExp(r'\s'), ''),
          ));
        },
        child: const Text('Lưu'),
      ),
    ],
  );
}
