import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../assignment/domain/entities/manager_assignment.dart';
import '../../../../assignment/domain/repositories/manager_assignment_repository.dart';
import '../../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/manager_access.dart';
import '../../domain/usecases/resolve_manager_access.dart';

/// The four bottom tabs of the Manager app. Pages opened from the dashboard
/// keep the nav bar with "Trang chủ" selected.
class ManagerBottomNavigation extends StatelessWidget {
  const ManagerBottomNavigation({required this.selectedIndex, super.key});

  final int selectedIndex;

  static const _routes = [
    AppRoutes.managerHome,
    AppRoutes.managerRooms,
    AppRoutes.managerNotifications,
    AppRoutes.managerAccount,
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: NavigationBar(
          selectedIndex: selectedIndex,
          height: 68,
          backgroundColor: colors.surface,
          indicatorColor: colors.primary.withValues(alpha: .12),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (index) {
            if (index == selectedIndex &&
                ModalRoute.of(context)?.settings.name == _routes[index]) {
              return;
            }
            Navigator.of(context).pushNamedAndRemoveUntil(
              _routes[index],
              (route) => index != 0 && route.settings.name == _routes[0],
            );
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Trang chủ',
            ),
            NavigationDestination(
              icon: Icon(Icons.bed_outlined),
              selectedIcon: Icon(Icons.bed_rounded),
              label: 'Phòng',
            ),
            NavigationDestination(
              icon: Icon(Icons.notifications_none_rounded),
              selectedIcon: Icon(Icons.notifications_rounded),
              label: 'Thông báo',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Tài khoản',
            ),
          ],
        ),
      ),
    );
  }
}

/// Re-checks the Manager's assignment every time a Manager page opens, then
/// builds the page only when the account is active and (optionally) holds the
/// permission the page needs.
class ManagerGate extends StatefulWidget {
  const ManagerGate({
    required this.managerId,
    required this.onSignOut,
    required this.builder,
    this.permission,
    super.key,
  });

  final String managerId;
  final ManagerPermission? permission;
  final VoidCallback onSignOut;
  final Widget Function(BuildContext context, ManagerAccess access) builder;

  @override
  State<ManagerGate> createState() => _ManagerGateState();
}

class _ManagerGateState extends State<ManagerGate> {
  late final Future<ManagerAccessResult> _result;

  @override
  void initState() {
    super.initState();
    _result = ResolveManagerAccess(context.read<ManagerAssignmentRepository>())(
      widget.managerId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return FutureBuilder<ManagerAccessResult>(
      future: _result,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _Blocked(
            icon: Icons.error_outline_rounded,
            title: 'Không thể kiểm tra quyền truy cập',
            message: '${snapshot.error}',
            onSignOut: widget.onSignOut,
          );
        }
        final result = snapshot.data;
        if (result == null) {
          return Scaffold(
            backgroundColor: palette.background,
            body: Center(child: CircularProgressIndicator(color: palette.blue)),
          );
        }
        switch (result) {
          case ManagerAccessDenied():
            return _Blocked(
              icon: Icons.lock_outline_rounded,
              title: result.title,
              message: result.message,
              onSignOut: widget.onSignOut,
            );
          case ManagerAccessGranted(:final access):
            final permission = widget.permission;
            if (permission != null && !access.can(permission)) {
              return _Blocked(
                icon: Icons.admin_panel_settings_outlined,
                title: 'Chưa được cấp quyền',
                message:
                    'Chủ nhà chưa cấp quyền "${permission.title}" cho bạn.',
                onSignOut: null,
              );
            }
            return widget.builder(context, access);
        }
      },
    );
  }
}

class _Blocked extends StatelessWidget {
  const _Blocked({
    required this.icon,
    required this.title,
    required this.message,
    required this.onSignOut,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: onSignOut == null
          ? AppBar(
              backgroundColor: palette.background,
              surfaceTintColor: Colors.transparent,
            )
          : null,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RenterMessage(icon: icon, title: title),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: palette.secondary),
                  ),
                  if (onSignOut != null) ...[
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: onSignOut,
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Đăng xuất'),
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.blue,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(50),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
