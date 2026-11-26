import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../auth/presentation/bloc/auth_cubit.dart';
import '../../domain/entities/tenant_dashboard.dart';
import '../bloc/tenant_dashboard_cubit.dart';
import '../widgets/tenant_bottom_nav.dart';
import '../widgets/tenant_dashboard_cards.dart';
import '../widgets/tenant_dashboard_header.dart';

class TenantDashboardPage extends StatelessWidget {
  const TenantDashboardPage({super.key});

  void _unavailable(BuildContext context, String feature) =>
      showTenantPlaceholder(context, feature);

  void _account(BuildContext context) => showTenantAccountSheet(context);

  void _openContract(BuildContext context) =>
      Navigator.of(context).pushNamed(AppRoutes.tenantContract);

  @override
  Widget build(BuildContext context) {
    final user = context.read<AuthCubit>().currentUser;
    final theme = Theme.of(context);
    if (user == null) {
      return Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => Navigator.of(
              context,
            ).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false),
            child: const Text('Đăng nhập lại'),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        top: false,
        bottom: false,
        child: BlocBuilder<TenantDashboardCubit, TenantDashboardState>(
          builder: (context, state) => switch (state) {
            TenantDashboardLoading() => const SafeArea(
              child: Center(child: CircularProgressIndicator()),
            ),
            TenantDashboardFailure() => SafeArea(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Không thể tải thông tin người thuê.'),
                    TextButton(
                      onPressed: () =>
                          context.read<TenantDashboardCubit>().load(user.id),
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            ),
            TenantDashboardLoaded(:final dashboard) => _content(
              context,
              user.displayName,
              dashboard,
            ),
          },
        ),
      ),
      bottomNavigationBar: const TenantBottomNav(selectedIndex: 0),
    );
  }

  Widget _content(
    BuildContext context,
    String name,
    TenantDashboard dashboard,
  ) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TenantDashboardHeader(
                name: name,
                unreadNotifications: dashboard.unreadNotifications,
                onNotifications: () => _unavailable(context, 'Thông báo'),
                onAccount: () => _account(context),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TenantPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 12,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _shortcut(
                            context,
                            Icons.description_outlined,
                            'Hợp đồng',
                            selected: true,
                          ),
                          _shortcut(
                            context,
                            Icons.receipt_long_outlined,
                            'Hóa đơn',
                          ),
                          _shortcut(context, Icons.build_outlined, 'Yêu cầu'),
                          _shortcut(
                            context,
                            Icons.notifications_none_rounded,
                            'Thông báo',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TenantRoomCard(
                      dashboard: dashboard,
                      onTap: () => _unavailable(context, 'Chi tiết phòng'),
                    ),
                    const SizedBox(height: 14),
                    TenantContractCard(
                      contract: dashboard.contract,
                      onDetail: () => _openContract(context),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tiện ích nhanh',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _unavailable(context, 'Tiện ích'),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                          ),
                          label: const Text('Xem thêm'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _utility(context, Icons.bolt_rounded, 'Chỉ số điện'),
                        const SizedBox(width: 10),
                        _utility(
                          context,
                          Icons.water_drop_outlined,
                          'Chỉ số nước',
                        ),
                        const SizedBox(width: 10),
                        _utility(
                          context,
                          Icons.headset_mic_outlined,
                          'Hỗ trợ',
                          color: const Color(0xFFA78BFA),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Dữ liệu minh họa cho tài khoản demo',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _shortcut(
    BuildContext context,
    IconData icon,
    String title, {
    bool selected = false,
  }) {
    final theme = Theme.of(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () =>
            selected ? _openContract(context) : _unavailable(context, title),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(
                    alpha: selected ? .22 : .1,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(
                      alpha: selected ? .9 : .25,
                    ),
                  ),
                ),
                child: Icon(icon, color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 6),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _utility(
    BuildContext context,
    IconData icon,
    String title, {
    Color? color,
  }) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.primary;
    return Expanded(
      child: Material(
        color: tint.withValues(alpha: .1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tint.withValues(alpha: .3)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _unavailable(context, title),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
            child: Column(
              children: [
                Icon(icon, color: tint, size: 28),
                const SizedBox(height: 5),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
