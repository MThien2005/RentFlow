import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../auth/presentation/bloc/auth_cubit.dart';

void showTenantPlaceholder(BuildContext context, String feature) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$feature đang được xây dựng.')));
}

void showTenantAccountSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: ListTile(
        leading: const Icon(Icons.logout_rounded),
        title: const Text('Đăng xuất'),
        onTap: () async {
          Navigator.pop(sheetContext);
          await context.read<AuthCubit>().signOut();
          if (!context.mounted) return;
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
        },
      ),
    ),
  );
}

/// Bottom navigation shared by the Tenant pages.
class TenantBottomNav extends StatelessWidget {
  const TenantBottomNav({required this.selectedIndex, super.key});

  final int selectedIndex;

  static const _titles = ['Trang chủ', 'Hợp đồng', 'Hóa đơn', 'Yêu cầu'];

  void _select(BuildContext context, int index) {
    if (index == selectedIndex) return;
    switch (index) {
      case 0:
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil(AppRoutes.tenantHome, (_) => false);
      case 1:
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.tenantContract,
          (route) => route.settings.name == AppRoutes.tenantHome,
        );
      case 2:
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.tenantBills,
          (route) => route.settings.name == AppRoutes.tenantHome,
        );
      case 3:
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.tenantMaintenance,
          (route) => route.settings.name == AppRoutes.tenantHome,
        );
      case 4:
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.tenantAccount,
          (route) => route.settings.name == AppRoutes.tenantHome,
        );
      default:
        showTenantPlaceholder(context, _titles[index]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: NavigationBar(
            height: 72,
            backgroundColor: theme.colorScheme.surface,
            indicatorColor: theme.colorScheme.primary.withValues(alpha: .12),
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) => _select(context, index),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Trang chủ',
              ),
              NavigationDestination(
                icon: Icon(Icons.description_outlined),
                selectedIcon: Icon(Icons.description_rounded),
                label: 'Hợp đồng',
              ),
              NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long_rounded),
                label: 'Hóa đơn',
              ),
              NavigationDestination(
                icon: Icon(Icons.build_outlined),
                label: 'Yêu cầu',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                label: 'Cá nhân',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
