import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/notifications/domain/entities/in_app_notification.dart';
import 'package:rentflow/features/notifications/domain/repositories/notification_repository.dart';
import 'package:rentflow/features/notifications/presentation/widgets/notification_center.dart';

void main() {
  testWidgets('filters notifications and opens the selected item', (
    tester,
  ) async {
    final repository = _TestNotificationRepository(_fixtures());
    String? openedId;
    await tester.pumpWidget(
      _app(repository, onOpen: (_, item) async => openedId = item.id),
    );
    await tester.pumpAndSettle();

    expect(find.text('Invoice notice'), findsOneWidget);
    expect(find.text('Repair notice'), findsOneWidget);
    await tester.tap(find.text('Hóa đơn').first);
    await tester.pumpAndSettle();
    expect(find.text('Invoice notice'), findsOneWidget);
    expect(find.text('Repair notice'), findsNothing);

    await tester.tap(find.text('Invoice notice'));
    await tester.pumpAndSettle();
    expect(openedId, 'invoice-1');
    expect(repository.readIds, contains('invoice-1'));
  });

  testWidgets(
    'long press enables selection and category changes clear selection',
    (tester) async {
      final repository = _TestNotificationRepository(_fixtures());
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Invoice notice'));
      await tester.pumpAndSettle();
      expect(find.text('1 đã chọn'), findsOneWidget);
      expect(find.byTooltip('Xóa đã chọn'), findsOneWidget);

      await tester.tap(find.text('Sửa chữa').first);
      await tester.pumpAndSettle();
      expect(find.text('0 đã chọn'), findsOneWidget);
      expect(find.text('Repair notice'), findsOneWidget);
    },
  );

  testWidgets('selected bulk read and delete update the repository', (
    tester,
  ) async {
    final repository = _TestNotificationRepository(_fixtures());
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Invoice notice'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Chọn tất cả trong tab hiện tại'));
    await tester.pumpAndSettle();
    expect(find.text('2 đã chọn'), findsOneWidget);

    await tester.tap(find.byTooltip('Đánh dấu đã đọc'));
    await tester.pumpAndSettle();
    expect(repository.bulkReadCalls.single, {'invoice-1', 'repair-1'});
    expect(find.text('Thông báo'), findsOneWidget);

    await tester.longPress(find.text('Invoice notice'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Xóa đã chọn'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sẽ xóa 1 thông báo'), findsOneWidget);
    await tester.tap(find.text('Xóa').last);
    await tester.pumpAndSettle();
    expect(repository.hiddenIds, contains('invoice-1'));
    expect(find.text('Invoice notice'), findsNothing);
  });

  testWidgets('incoming notifications are not added to an active selection', (
    tester,
  ) async {
    final repository = _TestNotificationRepository(
      _fixtures().take(1).toList(),
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Invoice notice'));
    await tester.pumpAndSettle();
    repository.emit([
      ..._fixtures(),
      _notice('invoice-2', InAppNotificationType.invoiceIssued),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('1 đã chọn'), findsOneWidget);
    expect(find.byType(Checkbox), findsNWidgets(3));
    expect(
      (tester.widget<Checkbox>(find.byType(Checkbox).last)).value,
      isFalse,
    );
  });

  testWidgets('mark all read and delete all have the expected scope', (
    tester,
  ) async {
    final repository = _TestNotificationRepository(_fixtures());
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Thao tác thông báo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đánh dấu tất cả đã đọc'));
    await tester.pumpAndSettle();
    expect(repository.bulkReadCalls.single, {'invoice-1', 'repair-1'});

    await tester.tap(find.byTooltip('Thao tác thông báo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa tất cả thông báo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('toàn bộ tài khoản'), findsOneWidget);
    await tester.tap(find.text('Xóa').last);
    await tester.pumpAndSettle();
    expect(repository.hiddenIds, {'invoice-1', 'repair-1'});
  });
}

Widget _app(
  _TestNotificationRepository repository, {
  Future<void> Function(BuildContext, InAppNotification)? onOpen,
}) => MaterialApp(
  home: NotificationCenter(
    repository: repository,
    description: 'Theo dõi các cập nhật mới nhất.',
    bottomNavigationBar: const SizedBox(height: 1),
    onOpen: onOpen ?? (_, __) async {},
  ),
);

List<InAppNotification> _fixtures() => [
  _notice('invoice-1', InAppNotificationType.invoiceIssued),
  _notice('repair-1', InAppNotificationType.maintenanceRequestCreated),
];

InAppNotification _notice(String id, InAppNotificationType type) =>
    InAppNotification(
      id: id,
      type: type,
      title: type == InAppNotificationType.invoiceIssued
          ? 'Invoice notice'
          : 'Repair notice',
      body: 'Thông báo kiểm thử.',
      createdAt: DateTime(2026, 12, 31, 9),
      isRead: false,
    );

class _TestNotificationRepository implements NotificationRepository {
  _TestNotificationRepository(List<InAppNotification> initial)
    : _items = initial;
  final _changes = StreamController<List<InAppNotification>>.broadcast();
  List<InAppNotification> _items;
  final readIds = <String>[];
  final hiddenIds = <String>{};
  final bulkReadCalls = <Set<String>>[];

  void emit(List<InAppNotification> items) {
    _items = items;
    _changes.add(items);
  }

  @override
  Stream<List<InAppNotification>> watchNotifications() =>
      Stream<List<InAppNotification>>.multi((controller) {
        controller.add(_items);
        final sub = _changes.stream.listen(controller.add);
        controller.onCancel = sub.cancel;
      });

  @override
  Stream<int> watchUnreadCount() => watchNotifications().map(
    (items) => items.where((item) => !item.isRead).length,
  );

  @override
  Future<void> markRead(String notificationId) async =>
      readIds.add(notificationId);

  @override
  Future<void> markReadMany(List<String> notificationIds) async {
    bulkReadCalls.add(notificationIds.toSet());
    readIds.addAll(notificationIds);
  }

  @override
  Future<void> hide(String notificationId) async {
    hiddenIds.add(notificationId);
    emit(_items.where((item) => item.id != notificationId).toList());
  }

  @override
  Future<void> hideMany(List<String> notificationIds) async {
    hiddenIds.addAll(notificationIds);
    emit(_items.where((item) => !hiddenIds.contains(item.id)).toList());
  }
}
