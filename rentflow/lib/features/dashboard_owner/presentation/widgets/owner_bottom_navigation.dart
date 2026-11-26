import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../app/router/app_routes.dart';

class OwnerBottomNavigation extends StatelessWidget {
  const OwnerBottomNavigation({required this.selectedIndex, super.key});

  final int selectedIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isIOS = theme.platform == TargetPlatform.iOS;
    final destinations = <_Destination>[
      const _Destination(
        'Trang chủ',
        Icons.home_rounded,
        AppRoutes.ownerDashboard,
      ),
      const _Destination('Nhà trọ', Icons.home_work_outlined, AppRoutes.houses),
      const _Destination('Phòng', Icons.bed_outlined, AppRoutes.rooms),
      const _Destination('Dịch vụ', Icons.tune_rounded, AppRoutes.services),
      const _Destination('Thêm', Icons.grid_view_rounded, AppRoutes.more),
    ];

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: isIOS
            ? CupertinoTabBar(
                currentIndex: selectedIndex,
                backgroundColor: colors.surface,
                activeColor: colors.primary,
                inactiveColor: colors.onSurfaceVariant,
                border: const Border(
                  top: BorderSide(color: Colors.transparent, width: 0),
                ),
                onTap: (index) => _open(context, destinations[index]),
                items: [
                  for (final destination in destinations)
                    BottomNavigationBarItem(
                      icon: Icon(destination.icon),
                      label: destination.label,
                    ),
                ],
              )
            : NavigationBar(
                selectedIndex: selectedIndex,
                height: 72,
                backgroundColor: colors.surface,
                indicatorColor: colors.primary.withValues(alpha: .12),
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                onDestinationSelected: (index) =>
                    _open(context, destinations[index]),
                destinations: [
                  for (final destination in destinations)
                    NavigationDestination(
                      icon: Icon(destination.icon),
                      selectedIcon: Icon(destination.icon),
                      label: destination.label,
                    ),
                ],
              ),
      ),
    );
  }

  void _open(BuildContext context, _Destination destination) {
    final navigator = Navigator.of(context);
    final currentRoute = ModalRoute.of(context)?.settings.name;

    if (destination.route == AppRoutes.ownerDashboard) {
      var dashboardFound = false;
      navigator.popUntil((route) {
        dashboardFound = route.settings.name == AppRoutes.ownerDashboard;
        return dashboardFound || route.isFirst;
      });
      if (!dashboardFound) {
        navigator.pushNamedAndRemoveUntil(
          AppRoutes.ownerDashboard,
          (_) => false,
        );
      }
      return;
    }

    if (currentRoute == destination.route) return;

    if (currentRoute == AppRoutes.ownerDashboard) {
      navigator.pushNamed(destination.route);
    } else if (_isOwnerTabRoute(currentRoute)) {
      navigator.pushReplacementNamed(destination.route);
    } else {
      navigator.pushNamedAndRemoveUntil(
        destination.route,
        (route) =>
            route.settings.name == AppRoutes.ownerDashboard || route.isFirst,
      );
    }
  }

  bool _isOwnerTabRoute(String? routeName) => const {
    AppRoutes.ownerDashboard,
    AppRoutes.houses,
    AppRoutes.rooms,
    AppRoutes.services,
    AppRoutes.more,
  }.contains(routeName);
}

class _Destination {
  const _Destination(this.label, this.icon, this.route);

  final String label;
  final IconData icon;
  final String route;
}
