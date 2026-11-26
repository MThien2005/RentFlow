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
    super.key,
  });

  final AuthUser user;
  final ManagerAccess access;
  final VoidCallback onSignOut;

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
}
