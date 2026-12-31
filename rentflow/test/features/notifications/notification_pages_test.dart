import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/router/owner_sections.dart';
import 'package:rentflow/features/dashboard_owner/presentation/pages/owner_placeholder_page.dart';
import 'package:rentflow/features/notifications/domain/entities/in_app_notification.dart';
import 'package:rentflow/features/notifications/domain/repositories/notification_repository.dart';
import 'package:rentflow/features/tenant/dashboard/presentation/pages/tenant_notifications_page.dart';

void main() {
  testWidgets('Owner notifications entry opens the notification center', (
    tester,
  ) async {
    final repository = _TestNotificationRepository();
    await tester.pumpWidget(
      RepositoryProvider<NotificationRepository>.value(
        value: repository,
        child: const MaterialApp(
          home: OwnerPlaceholderPage(section: OwnerSections.notifications),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Thông báo'), findsOneWidget);
    expect(
      find.text('Thông báo hóa đơn và sửa chữa được đồng bộ từ Firestore.'),
      findsOneWidget,
    );
    expect(find.text('Hóa đơn thuê nhà đã được cập nhật'), findsOneWidget);
    expect(find.text('Hóa đơn'), findsWidgets);
  });

  testWidgets('Tenant notification page shows Firestore notifications', (
    tester,
  ) async {
    final repository = _TestNotificationRepository();
    await tester.pumpWidget(
      RepositoryProvider<NotificationRepository>.value(
        value: repository,
        child: const MaterialApp(home: TenantNotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Thông báo'), findsOneWidget);
    expect(
      find.text('Thông báo hóa đơn, hợp đồng và sửa chữa được đồng bộ.'),
      findsOneWidget,
    );
    expect(find.text('Hóa đơn thuê nhà đã được cập nhật'), findsOneWidget);
    expect(find.text('Trang chủ'), findsOneWidget);
  });
}

class _TestNotificationRepository implements NotificationRepository {
  static final _notification = InAppNotification(
    id: 'invoice-test_TENANT',
    type: InAppNotificationType.invoiceIssued,
    title: 'Hóa đơn thuê nhà đã được cập nhật',
    body: 'Hóa đơn tháng 12 đã được phát hành.',
    createdAt: DateTime(2026, 12, 10, 9),
    isRead: false,
    invoiceId: 'invoice-test',
  );

  @override
  Stream<List<InAppNotification>> watchNotifications() =>
      Stream.value([_notification]);

  @override
  Stream<int> watchUnreadCount() => Stream.value(1);

  @override
  Future<void> markRead(String notificationId) async {}

  @override
  Future<void> markReadMany(List<String> notificationIds) async {}

  @override
  Future<void> hide(String notificationId) async {}

  @override
  Future<void> hideMany(List<String> notificationIds) async {}
}
