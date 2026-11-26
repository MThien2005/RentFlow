import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../../room/presentation/widgets/room_ui.dart';
import '../../../dashboard/domain/entities/manager_overview.dart';
import '../../../dashboard/presentation/bloc/manager_overview_cubit.dart';
import '../../../dashboard/presentation/widgets/manager_shell_widgets.dart';

/// Notifications are derived from live data the Manager is allowed to see:
/// unpaid bills, expiring contracts and open repair requests.
class ManagerNotificationPage extends StatelessWidget {
  const ManagerNotificationPage({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final state = context.watch<ManagerOverviewCubit>().state;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Thông báo'),
      bottomNavigationBar: const ManagerBottomNavigation(selectedIndex: 2),
      body: switch (state) {
        ManagerOverviewLoading() => Center(
          child: CircularProgressIndicator(color: palette.blue),
        ),
        ManagerOverviewFailure(:final message) => RenterMessage(
          icon: Icons.error_outline_rounded,
          title: message,
          actionLabel: 'Thử lại',
          onAction: () => context.read<ManagerOverviewCubit>().load(),
        ),
        ManagerOverviewLoaded(:final overview) => _list(
          context,
          overview,
          palette,
        ),
      },
    );
  }

  Widget _list(
    BuildContext context,
    ManagerOverview overview,
    RoomPalette palette,
  ) {
    final items = <Widget>[];
    void add(
      IconData icon,
      String title,
      String line,
      String route,
      Object id,
    ) {
      items
        ..add(
          OwnerListTile(
            leading: OwnerIconTile(icon: icon, size: 44),
            title: title,
            lines: [line],
            trailing: Icon(Icons.chevron_right_rounded, color: palette.muted),
            onTap: () => Navigator.of(context).pushNamed(route, arguments: id),
          ),
        )
        ..add(const SizedBox(height: 8));
    }

    for (final invoice in overview.unpaidInvoices) {
      add(
        Icons.receipt_long_outlined,
        'Hóa đơn ${invoice.code} chưa thanh toán',
        '${invoice.tenantName} • ${invoice.roomCode} • hạn ${formatDate(invoice.dueDate)}',
        AppRoutes.managerBillDetail,
        invoice.id,
      );
    }
    for (final contract in overview.expiringContracts) {
      add(
        Icons.description_outlined,
        'Hợp đồng sắp hết hạn',
        '${contract.tenantName} • ${contract.roomCode} • ${formatDate(contract.endDate)}',
        AppRoutes.managerContractDetail,
        contract.contractId,
      );
    }
    for (final request in overview.recentRepairs.where(
      (request) => !request.isFinished,
    )) {
      add(
        Icons.build_outlined,
        'Yêu cầu sửa chữa ${request.code}',
        'Phòng ${request.roomCode} • ${request.title}',
        AppRoutes.managerMaintenanceDetail,
        request.id,
      );
    }
    if (items.isEmpty) {
      return const RenterMessage(
        icon: Icons.notifications_none_rounded,
        title: 'Chưa có thông báo nào.',
      );
    }
    return RefreshIndicator(
      color: palette.blue,
      onRefresh: () => context.read<ManagerOverviewCubit>().load(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: items,
      ),
    );
  }
}
