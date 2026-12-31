import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../assignment/domain/entities/manager_assignment.dart';
import '../../../../assignment/domain/repositories/manager_assignment_repository.dart';
import '../../../../notifications/domain/repositories/notification_repository.dart';
import '../../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/manager_access.dart';
import '../../domain/usecases/watch_manager_access.dart';

/// The Manager bottom tabs. Pages opened from the dashboard
/// keep the nav bar with "Trang chủ" selected.
class ManagerBottomNavigation extends StatefulWidget {
  const ManagerBottomNavigation({required this.selectedIndex, super.key});

  final int selectedIndex;

  static const _routes = [
    AppRoutes.managerHome,
    AppRoutes.managerRooms,
    AppRoutes.managerNotifications,
    AppRoutes.managerAccount,
    AppRoutes.managerMore,
  ];

  @override
  State<ManagerBottomNavigation> createState() =>
      _ManagerBottomNavigationState();
}

class _ManagerBottomNavigationState extends State<ManagerBottomNavigation> {
  late Stream<int> _unreadStream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _unreadStream = context.read<NotificationRepository>().watchUnreadCount();
  }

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
          selectedIndex: widget.selectedIndex,
          height: 68,
          backgroundColor: colors.surface,
          indicatorColor: colors.primary.withValues(alpha: .12),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (index) {
            if (index == widget.selectedIndex &&
                ModalRoute.of(context)?.settings.name ==
                    ManagerBottomNavigation._routes[index]) {
              return;
            }
            Navigator.of(context).pushNamedAndRemoveUntil(
              ManagerBottomNavigation._routes[index],
              (route) =>
                  index != 0 &&
                  route.settings.name == ManagerBottomNavigation._routes[0],
            );
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home_rounded),
              label: 'Trang chủ',
            ),
            NavigationDestination(
              icon: const Icon(Icons.bed_outlined),
              selectedIcon: const Icon(Icons.bed_rounded),
              label: 'Phòng',
            ),
            NavigationDestination(
              icon: _ManagerUnreadIcon(
                stream: _unreadStream,
                icon: Icons.notifications_none_rounded,
              ),
              selectedIcon: _ManagerUnreadIcon(
                stream: _unreadStream,
                icon: Icons.notifications_rounded,
              ),
              label: 'Thông báo',
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline_rounded),
              selectedIcon: const Icon(Icons.person_rounded),
              label: 'Tài khoản',
            ),
            NavigationDestination(
              icon: const Icon(Icons.grid_view_outlined),
              selectedIcon: const Icon(Icons.grid_view_rounded),
              label: 'Khác',
            ),
          ],
        ),
      ),
    );
  }
}

class _ManagerUnreadIcon extends StatelessWidget {
  const _ManagerUnreadIcon({required this.stream, required this.icon});

  final Stream<int> stream;
  final IconData icon;

  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
    stream: stream,
    builder: (context, snapshot) {
      final unread = snapshot.data ?? 0;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(icon),
          if (unread > 0)
            Positioned(
              right: -6,
              top: -5,
              child: Container(
                constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                padding: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.error,
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: Text(
                  unread > 99 ? '99+' : '$unread',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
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
  late final Stream<ManagerAccessResult> _results;

  @override
  void initState() {
    super.initState();
    _results = WatchManagerAccess(context.read<ManagerAssignmentRepository>())(
      widget.managerId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return StreamBuilder<ManagerAccessResult>(
      stream: _results,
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
