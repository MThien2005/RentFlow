import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../notifications/domain/repositories/notification_repository.dart';
import '../../../../notifications/presentation/widgets/notification_center.dart';
import '../../../bill/presentation/pages/tenant_bill_detail_page.dart';
import '../widgets/tenant_bottom_nav.dart';

class TenantNotificationsPage extends StatelessWidget {
  const TenantNotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = context.read<NotificationRepository>();
    return NotificationCenter(
      repository: repository,
      description: 'Thông báo hóa đơn, hợp đồng và sửa chữa được đồng bộ.',
      bottomNavigationBar: const TenantBottomNav(selectedIndex: 0),
      onOpen: (context, notification) async {
        if (notification.invoiceId case final invoiceId?) {
          await Navigator.of(context).pushNamed(
            AppRoutes.tenantBillDetail,
            arguments: TenantBillNotificationTarget(
              invoiceId: invoiceId,
              issuedAt: notification.createdAt,
            ),
          );
        } else if (notification.maintenanceRequestId case final requestId?) {
          await Navigator.of(
            context,
          ).pushNamed(AppRoutes.tenantMaintenanceDetail, arguments: requestId);
        } else if (notification.contractId != null) {
          await Navigator.of(context).pushNamed(AppRoutes.tenantContract);
        }
      },
    );
  }
}
