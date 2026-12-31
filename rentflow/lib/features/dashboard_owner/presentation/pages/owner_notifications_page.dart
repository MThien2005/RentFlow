import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../notifications/domain/repositories/notification_repository.dart';
import '../../../notifications/presentation/widgets/notification_center.dart';
import '../widgets/owner_bottom_navigation.dart';

class OwnerNotificationsPage extends StatelessWidget {
  const OwnerNotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = context.read<NotificationRepository>();
    return NotificationCenter(
      repository: repository,
      description: 'Thông báo hóa đơn và sửa chữa được đồng bộ từ Firestore.',
      bottomNavigationBar: const OwnerBottomNavigation(selectedIndex: 4),
      onOpen: (context, notification) async {
        if (notification.invoiceId case final invoiceId?) {
          await Navigator.of(
            context,
          ).pushNamed(AppRoutes.billDetails, arguments: invoiceId);
        } else if (notification.maintenanceRequestId case final requestId?) {
          await Navigator.of(
            context,
          ).pushNamed(AppRoutes.maintenanceDetails, arguments: requestId);
        }
      },
    );
  }
}
