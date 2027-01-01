import '../entities/in_app_notification.dart';

abstract interface class NotificationRepository {
  Stream<List<InAppNotification>> watchNotifications();
  Stream<int> watchUnreadCount();
  Future<void> markRead(String notificationId);
  Future<void> markReadMany(List<String> notificationIds);
  Future<void> hide(String notificationId);
  Future<void> hideMany(List<String> notificationIds);
}
