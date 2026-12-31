import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../auth/presentation/bloc/auth_cubit.dart';
import '../../domain/entities/tenant_dashboard.dart';
import '../bloc/tenant_dashboard_cubit.dart';
import 'tenant_notifications_page.dart';
import '../widgets/tenant_bottom_nav.dart';
import '../widgets/tenant_dashboard_cards.dart';
import '../widgets/tenant_dashboard_header.dart';
import '../../../../notifications/domain/repositories/notification_repository.dart';

class TenantDashboardPage extends StatelessWidget {
  const TenantDashboardPage({super.key});

  void _unavailable(BuildContext context, String feature) =>
      showTenantPlaceholder(context, feature);

  void _account(BuildContext context) => showTenantAccountSheet(context);

  void _openContract(BuildContext context) =>
      Navigator.of(context).pushNamed(AppRoutes.tenantContract);

  void _openBills(BuildContext context) =>
      Navigator.of(context).pushNamed(AppRoutes.tenantBills);

  void _openNotifications(BuildContext context) {
    final route = Theme.of(context).platform == TargetPlatform.iOS
        ? CupertinoPageRoute<void>(
            builder: (_) => const TenantNotificationsPage(),
          )
        : MaterialPageRoute<void>(
            builder: (_) => const TenantNotificationsPage(),
          );
    Navigator.of(context).push(route);
  }

  Future<void> _openLink(BuildContext context, String userId) async {
    final cubit = context.read<TenantDashboardCubit>();
    await Navigator.of(context).pushNamed(AppRoutes.tenantLink);
    if (context.mounted) await cubit.load(userId);
  }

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
            TenantDashboardUnlinked() => SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.home_work_outlined, size: 52),
                      const SizedBox(height: 14),
                      Text(
                        'Chào ${user.displayName}',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Tài khoản của bạn chưa có hồ sơ thuê được liên kết.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => _openLink(context, user.id),
                        icon: const Icon(Icons.link_rounded),
                        label: const Text('Nhập mã liên kết'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            TenantDashboardLinked() => SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.home_work_outlined, size: 52),
                      const SizedBox(height: 14),
                      Text(
                        'Chào ${user.displayName}',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Bạn hiện không có hợp đồng thuê đang hiệu lực.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Liên kết hợp đồng mới để tiếp tục sử dụng dịch vụ RentFlow.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => _openLink(context, user.id),
                          icon: const Icon(Icons.link_rounded),
                          label: const Text('Liên kết hợp đồng mới'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _openContract(context),
                          icon: const Icon(Icons.history_rounded),
                          label: const Text('Xem lịch sử hợp đồng'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            TenantDashboardLoaded(:final dashboard, :final dashboards) =>
              _content(context, user.displayName, dashboard, dashboards),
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
    List<TenantDashboard> dashboards,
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
              StreamBuilder<int>(
                stream: context
                    .read<NotificationRepository>()
                    .watchUnreadCount(),
                builder: (context, notificationSnapshot) =>
                    TenantDashboardHeader(
                      name: name,
                      unreadNotifications: notificationSnapshot.data ?? 0,
                      onNotifications: () => _openNotifications(context),
                      onAccount: () => _account(context),
                    ),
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
                            onTap: () => _openBills(context),
                          ),
                          _shortcut(context, Icons.build_outlined, 'Yêu cầu'),
                          _shortcut(
                            context,
                            Icons.notifications_none_rounded,
                            'Thông báo',
                            onTap: () => _openNotifications(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (dashboards.length > 1) ...[
                      TenantPanel(
                        child: Row(
                          children: [
                            Icon(
                              Icons.swap_horiz_rounded,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  key: const ValueKey(
                                    'tenant-active-contract-selector',
                                  ),
                                  isExpanded: true,
                                  value: dashboard.contract.id,
                                  selectedItemBuilder: (context) => dashboards
                                      .map(
                                        (item) => Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            '${item.property.name ?? 'Nhà trọ'} · Phòng ${item.room.number ?? item.room.id}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall,
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  items: dashboards
                                      .map(
                                        (item) => DropdownMenuItem<String>(
                                          value: item.contract.id,
                                          child: Text(
                                            '${item.property.name ?? 'Nhà trọ'} · Phòng ${item.room.number ?? item.room.id}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (contractId) {
                                    if (contractId != null) {
                                      context
                                          .read<TenantDashboardCubit>()
                                          .selectContract(contractId);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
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
                    if (dashboard.isDemoData) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Dữ liệu minh họa cho tài khoản demo',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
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
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap:
            onTap ??
            (selected
                ? () => _openContract(context)
                : () => _unavailable(context, title)),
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
