import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../notifications/domain/entities/in_app_notification.dart';
import '../../../../notifications/domain/repositories/notification_repository.dart';
import '../../../../notifications/presentation/widgets/notification_center.dart';
import '../../../dashboard/presentation/widgets/manager_shell_widgets.dart';

class ManagerNotificationPage extends StatelessWidget {
  const ManagerNotificationPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = context.read<NotificationRepository>();
    return NotificationCenter(
      repository: repository,
      description: 'Thông báo mới nhất dành cho tài khoản của bạn.',
      bottomNavigationBar: const ManagerBottomNavigation(selectedIndex: 2),
      onOpen: (context, notification) async {
        final target = switch (notification.type) {
          InAppNotificationType.invoiceIssued ||
          InAppNotificationType.invoicePaymentReceived => (
            AppRoutes.managerBillDetail,
            notification.invoiceId,
          ),
          InAppNotificationType.maintenanceRequestCreated ||
          InAppNotificationType.maintenanceStatusUpdated => (
            AppRoutes.managerMaintenanceDetail,
            notification.maintenanceRequestId,
          ),
          InAppNotificationType.contractCreated ||
          InAppNotificationType.contractEnded => (
            AppRoutes.managerContractDetail,
            notification.contractId,
          ),
          InAppNotificationType.managerAssignmentUpdated => (
            AppRoutes.managerHome,
            null,
          ),
        };
        if (target.$2 != null) {
          await Navigator.of(
            context,
          ).pushNamed(target.$1, arguments: target.$2);
        } else if (notification.type ==
            InAppNotificationType.managerAssignmentUpdated) {
          await Navigator.of(context).pushNamed(target.$1);
        }
      },
    );
  }
}
