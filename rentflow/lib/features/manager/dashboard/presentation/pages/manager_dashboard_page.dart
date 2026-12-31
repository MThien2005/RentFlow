import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../assignment/domain/entities/manager_assignment.dart';
import '../../../../auth/domain/entities/auth_user.dart';
import '../../../../auth/presentation/widgets/rentflow_logo.dart';
import '../../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../../maintenance/presentation/widgets/owner_maintenance_widgets.dart';
import '../../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/manager_access.dart';
import '../../domain/entities/manager_overview.dart';
import '../bloc/manager_overview_cubit.dart';
import '../widgets/manager_shell_widgets.dart';

class ManagerDashboardPage extends StatelessWidget {
  const ManagerDashboardPage({
    required this.user,
    required this.access,
    super.key,
  });

  final AuthUser user;
  final ManagerAccess access;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: palette.background,
      bottomNavigationBar: const ManagerBottomNavigation(selectedIndex: 0),
      body: RefreshIndicator(
        color: palette.blue,
        backgroundColor: palette.surface,
        onRefresh: () => context.read<ManagerOverviewCubit>().load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            _Header(user: user, isDark: isDark),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _PropertyCard(name: access.propertyName),
                        const SizedBox(height: 14),
                        _Shortcuts(access: access),
                        const SizedBox(height: 18),
                        BlocBuilder<ManagerOverviewCubit, ManagerOverviewState>(
                          builder: (context, state) => switch (state) {
                            ManagerOverviewLoading() => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 40),
                              child: Center(
                                child: CircularProgressIndicator(
                                  color: palette.blue,
                                ),
                              ),
                            ),
                            ManagerOverviewFailure(:final message) =>
                              RenterMessage(
                                icon: Icons.error_outline_rounded,
                                title: message,
                                actionLabel: 'Thử lại',
                                onAction: () =>
                                    context.read<ManagerOverviewCubit>().load(),
                              ),
                            ManagerOverviewLoaded(:final overview) => _Overview(
                              overview: overview,
                              access: access,
                            ),
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.user, required this.isDark});

  final AuthUser user;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    final padding = MediaQuery.paddingOf(context);
    return Stack(
      key: const ValueKey('manager-dashboard-header'),
      children: [
        Positioned.fill(
          child: Align(
            alignment: Alignment.bottomRight,
            child: FractionallySizedBox(
              widthFactor: .62,
              heightFactor: .85,
              child: ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Colors.transparent, Colors.white, Colors.white],
                  stops: [0, .35, 1],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.white,
                      Colors.white,
                      Colors.transparent,
                    ],
                    stops: [0, .16, .86, 1],
                  ).createShader(bounds),
                  blendMode: BlendMode.dstIn,
                  child: ExcludeSemantics(
                    child: Image.asset(
                      isDark
                          ? 'assets/images/tenant_building_night.png'
                          : 'assets/images/tenant_building_day.png',
                      fit: BoxFit.cover,
                      alignment: Alignment.bottomRight,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            18 + padding.left,
            4 + padding.top,
            18 + padding.right,
            0,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      RentFlowLogo(size: 34, lightOnDark: isDark),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Thông báo',
                        onPressed: () => Navigator.of(
                          context,
                        ).pushNamed(AppRoutes.managerNotifications),
                        icon: Icon(
                          Icons.notifications_none_rounded,
                          color: palette.text,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Xin chào,',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.secondary,
                    ),
                  ),
                  Text(
                    user.displayName,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: palette.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OwnerPill(label: 'Quản lý viên', color: palette.blue),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PropertyCard extends StatelessWidget {
  const _PropertyCard({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.blue.withValues(alpha: .55)),
      ),
      child: Row(
        children: [
          Icon(Icons.home_work_outlined, color: palette.cyan, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: palette.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.access});

  final ManagerAccess access;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final items =
        <(IconData, String, String, ManagerPermission, Color)>[
          (
            Icons.bed_outlined,
            'Phòng',
            AppRoutes.managerRooms,
            ManagerPermission.rooms,
            palette.blue,
          ),
          (
            Icons.groups_outlined,
            'Người thuê',
            AppRoutes.managerRenters,
            ManagerPermission.tenants,
            palette.green,
          ),
          (
            Icons.description_outlined,
            'Hợp đồng',
            AppRoutes.managerContracts,
            ManagerPermission.contracts,
            palette.blue,
          ),
          (
            Icons.receipt_long_outlined,
            'Hóa đơn',
            AppRoutes.managerBills,
            ManagerPermission.bills,
            palette.cyan,
          ),
          (
            Icons.build_outlined,
            'Sửa chữa',
            AppRoutes.managerMaintenance,
            ManagerPermission.maintenance,
            palette.blue,
          ),
          (
            Icons.tune_rounded,
            'Dịch vụ',
            AppRoutes.managerServices,
            ManagerPermission.services,
            palette.cyan,
          ),
        ].where((item) {
          if (item.$4 == ManagerPermission.rooms) {
            return access.canReadRoomRecords;
          }
          return access.can(item.$4);
        }).toList();
    if (items.isEmpty) {
      return const RoomPanel(
        child: Text('Chủ nhà chưa cấp quyền chức năng nào cho bạn.'),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final width = (constraints.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: Semantics(
                  button: true,
                  label: item.$2,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => Navigator.of(context).pushNamed(item.$3),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 18,
                      ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        children: [
                          Icon(item.$1, color: item.$5, size: 30),
                          const SizedBox(height: 8),
                          Text(
                            item.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: palette.text,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.overview, required this.access});

  final ManagerOverview overview;
  final ManagerAccess access;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final rooms = overview.rooms;
    final stats = <(IconData, String, int, Color)>[
      if (rooms != null) ...[
        (Icons.bed_outlined, 'Tổng phòng', rooms.totalRooms, palette.blue),
        (Icons.key_rounded, 'Đang thuê', rooms.occupiedRooms, palette.green),
        (
          Icons.meeting_room_outlined,
          'Trống',
          rooms.vacantRooms,
          palette.amber,
        ),
      ],
      if (overview.activeContracts != null)
        (
          Icons.description_outlined,
          'HĐ hiệu lực',
          overview.activeContracts!,
          palette.cyan,
        ),
      if (access.can(ManagerPermission.bills))
        (
          Icons.receipt_long_outlined,
          'HĐ chưa thu',
          overview.unpaidInvoices.length,
          palette.red,
        ),
      if (overview.openRepairs != null)
        (
          Icons.build_outlined,
          'Đang sửa chữa',
          overview.openRepairs!,
          palette.red,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tổng quan',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: palette.text,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        if (overview.collectedVnd != null) ...[
          RoomPanel(
            child: Row(
              children: [
                Icon(Icons.payments_outlined, color: palette.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Đã thu (hóa đơn đã thanh toán)',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: palette.secondary),
                      ),
                      Text(
                        '${formatVnd(overview.collectedVnd!)}đ',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: palette.text,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 10.0;
            final width = (constraints.maxWidth - gap * 2) / 3;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final stat in stats)
                  SizedBox(
                    width: width,
                    child: RoomPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 12,
                      ),
                      child: Column(
                        children: [
                          Icon(stat.$1, color: stat.$4, size: 22),
                          const SizedBox(height: 6),
                          Text(
                            '${stat.$3}',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: palette.text,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              stat.$2,
                              maxLines: 1,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: palette.secondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (overview.recentRepairs.isNotEmpty) ...[
          const SizedBox(height: 22),
          _SectionHeader(
            title: 'Yêu cầu gần đây',
            action: 'Xem tất cả',
            route: AppRoutes.managerMaintenance,
          ),
          for (final request in overview.recentRepairs) ...[
            OwnerListTile(
              leading: const OwnerIconTile(
                icon: Icons.build_outlined,
                size: 44,
              ),
              title: '${request.code} · ${request.title}',
              lines: [
                'Phòng ${request.roomCode} • ${formatDate(request.createdAt)}',
              ],
              trailing: OwnerPill(
                label: ownerRepairStatusLabel(request.status),
                color: ownerRepairStatusColor(palette, request.status),
              ),
              onTap: () => Navigator.of(context).pushNamed(
                AppRoutes.managerMaintenanceDetail,
                arguments: request.id,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
        if (overview.unpaidInvoices.isNotEmpty) ...[
          const SizedBox(height: 18),
          _SectionHeader(
            title: 'Hóa đơn cần theo dõi',
            action: 'Xem tất cả',
            route: AppRoutes.managerBills,
          ),
          for (final invoice in overview.unpaidInvoices.take(3)) ...[
            OwnerListTile(
              leading: const OwnerIconTile(
                icon: Icons.receipt_long_outlined,
                size: 44,
              ),
              title: invoice.code,
              lines: [
                '${invoice.tenantName} • ${invoice.roomCode}',
                'Hạn ${formatDate(invoice.dueDate)}',
              ],
              trailing: Text(
                '${formatVnd(invoice.total)}đ',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: palette.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onTap: () => Navigator.of(
                context,
              ).pushNamed(AppRoutes.managerBillDetail, arguments: invoice.id),
            ),
            const SizedBox(height: 8),
          ],
        ],
        if (overview.expiringContracts.isNotEmpty) ...[
          const SizedBox(height: 18),
          _SectionHeader(
            title: 'Hợp đồng sắp hết hạn',
            action: 'Xem tất cả',
            route: AppRoutes.managerContracts,
          ),
          for (final contract in overview.expiringContracts.take(3)) ...[
            OwnerListTile(
              leading: const OwnerIconTile(
                icon: Icons.description_outlined,
                size: 44,
              ),
              title: contract.contractId.toUpperCase(),
              lines: [
                '${contract.tenantName} • ${contract.roomCode}',
                'Hết hạn ${formatDate(contract.endDate)}',
              ],
              trailing: const SizedBox.shrink(),
              onTap: () => Navigator.of(context).pushNamed(
                AppRoutes.managerContractDetail,
                arguments: contract.contractId,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.action,
    required this.route,
  });

  final String title;
  final String action;
  final String route;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: palette.text,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pushNamed(route),
            child: Text(action),
          ),
        ],
      ),
    );
  }
}
