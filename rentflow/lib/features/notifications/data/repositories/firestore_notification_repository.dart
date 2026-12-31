import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/in_app_notification.dart';
import '../../domain/repositories/notification_repository.dart';
import '../../../lifecycle/data/lifecycle_api_data_source.dart';

class FirestoreNotificationRepository implements NotificationRepository {
  FirestoreNotificationRepository(this._db, this._auth, [this._lifecycleApi]);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final LifecycleApiDataSource? _lifecycleApi;
  static const _managerPermissions = <String>{
    'maintenance',
    'bills',
    'contracts',
    'tenants',
    'rooms',
    'services',
    'utilityReadings',
    'revenue',
  };

  Future<String> _userDocumentId(String uid) async {
    final mapping = await _db.collection('AuthUidMappings').doc(uid).get();
    if (_auth.currentUser?.uid != uid) {
      throw StateError('Phiên đăng nhập đã kết thúc.');
    }
    final id = mapping.data()?['user_document_id'];
    if (id is! String || id.isEmpty || id.contains('/')) {
      throw StateError('Không thể xác minh tài khoản thông báo.');
    }
    return id;
  }

  Stream<List<InAppNotification>> _notificationsForSession() {
    final controller = StreamController<List<InAppNotification>>();
    final subscriptions = <StreamSubscription<dynamic>>[];
    var stopped = false;

    Future<void> stop() async {
      if (stopped) return;
      stopped = true;
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      subscriptions.clear();
      if (!controller.isClosed) await controller.close();
    }

    controller.onListen = () async {
      try {
        final user = _auth.currentUser;
        if (user == null || !user.emailVerified) {
          throw StateError('Vui lòng đăng nhập và xác minh email trước.');
        }
        final userDocumentId = await _userDocumentId(user.uid);
        if (stopped) return;
        subscriptions.add(
          _auth.authStateChanges().listen(
            (current) {
              if (!stopped && current?.uid != user.uid) {
                controller.addError(StateError('Phiên đăng nhập đã kết thúc.'));
                unawaited(stop());
              }
            },
            onError: (Object error, StackTrace stackTrace) {
              if (!stopped) controller.addError(error, stackTrace);
            },
          ),
        );
        final manager = await _db
            .collection('ManagerAssignments')
            .doc(user.uid)
            .get(const GetOptions(source: Source.server));
        if (manager.exists) {
          _watchManagerNotifications(
            user: user,
            managerData: manager.data() ?? const <String, dynamic>{},
            controller: controller,
            subscriptions: subscriptions,
            isStopped: () => stopped,
          );
          return;
        }
        final dataSubscription = _db
            .collection('Notifications')
            .where('recipient_user_id', isEqualTo: userDocumentId)
            .snapshots()
            .listen(
              (snapshot) {
                if (!stopped && _auth.currentUser?.uid == user.uid) {
                  try {
                    final notifications = snapshot.docs.map(_map).toList()
                      ..sort(
                        (left, right) =>
                            right.createdAt.compareTo(left.createdAt),
                      );
                    controller.add(List.unmodifiable(notifications));
                  } catch (error, stackTrace) {
                    controller.addError(error, stackTrace);
                  }
                }
              },
              onError: (Object error, StackTrace stackTrace) {
                if (!stopped) controller.addError(error, stackTrace);
              },
            );
        subscriptions.add(dataSubscription);
      } catch (error, stackTrace) {
        if (!stopped) {
          controller.addError(error, stackTrace);
          unawaited(stop());
        }
      }
    };
    controller.onCancel = stop;
    return controller.stream;
  }

  void _watchManagerNotifications({
    required User user,
    required Map<String, dynamic> managerData,
    required StreamController<List<InAppNotification>> controller,
    required List<StreamSubscription<dynamic>> subscriptions,
    required bool Function() isStopped,
  }) {
    final docs = <String, Map<String, dynamic>>{};
    final maintenanceDocs = <String, Map<String, dynamic>>{};
    final invoiceDocs = <String, Map<String, dynamic>>{};
    final contractDocs = <String, Map<String, dynamic>>{};
    final readIds = <String>{};
    final hiddenIds = <String>{};
    final propertySubscriptions = <StreamSubscription<dynamic>>[];

    void emit() {
      if (isStopped() || _auth.currentUser?.uid != user.uid) return;
      final notifications = <InAppNotification>[];
      for (final data in maintenanceDocs.values) {
        final status = data['request_status'];
        final requestId = data['request_id'];
        final createdAt = data['created_at'];
        final updatedAt = data['updated_at'];
        if (requestId is! String ||
            status is! String ||
            createdAt is! Timestamp ||
            updatedAt is! Timestamp) {
          continue;
        }
        final id = status == 'PENDING'
            ? '${requestId}_MANAGER_MAINTENANCE_REQUEST_CREATED'
            : '${requestId}_MANAGER_MAINTENANCE_$status';
        final body = switch (status) {
          'PENDING' => 'Người thuê đã gửi một yêu cầu sửa chữa.',
          'PROCESSING' when data['manager_id'] == user.uid =>
            'Bạn đã tiếp nhận yêu cầu sửa chữa.',
          'PROCESSING' => 'Yêu cầu sửa chữa đang được xử lý.',
          'COMPLETED' => 'Yêu cầu sửa chữa đã hoàn thành.',
          'REJECTED' => 'Yêu cầu sửa chữa đã bị từ chối.',
          _ => null,
        };
        if (body == null) continue;
        notifications.add(
          InAppNotification(
            id: id,
            type: status == 'PENDING'
                ? InAppNotificationType.maintenanceRequestCreated
                : InAppNotificationType.maintenanceStatusUpdated,
            title: status == 'PENDING'
                ? 'Yêu cầu sửa chữa mới'
                : 'Yêu cầu sửa chữa đã cập nhật',
            body: body,
            createdAt: (status == 'PENDING' ? createdAt : updatedAt).toDate(),
            isRead: readIds.contains(id),
            maintenanceRequestId: requestId,
            managerScoped: true,
          ),
        );
      }
      for (final entry in invoiceDocs.entries) {
        final data = entry.value;
        final invoiceId = data['invoice_id'];
        final issuedAt = data['issued_at'] ?? data['created_at'];
        if (invoiceId is! String || issuedAt is! Timestamp) continue;
        final issuedId = '${entry.key}_MANAGER_INVOICE_ISSUED';
        notifications.add(
          InAppNotification(
            id: issuedId,
            type: InAppNotificationType.invoiceIssued,
            title: 'Hóa đơn mới',
            body: 'Một hóa đơn mới đã được phát hành cho nhà trọ bạn quản lý.',
            createdAt: issuedAt.toDate(),
            isRead: readIds.contains(issuedId),
            invoiceId: invoiceId,
            managerScoped: true,
          ),
        );
        final paymentId = data['last_payment_transaction_id'];
        final updatedAt = data['updated_at'];
        if (paymentId is String &&
            paymentId.isNotEmpty &&
            (data['paid_amount'] is int && (data['paid_amount'] as int) > 0) &&
            updatedAt is Timestamp) {
          final paymentNotificationId =
              '${entry.key}_MANAGER_INVOICE_PAYMENT_$paymentId';
          notifications.add(
            InAppNotification(
              id: paymentNotificationId,
              type: InAppNotificationType.invoicePaymentReceived,
              title: 'Hóa đơn đã được thanh toán',
              body: 'Trạng thái thanh toán của hóa đơn đã được cập nhật.',
              createdAt: updatedAt.toDate(),
              isRead: readIds.contains(paymentNotificationId),
              invoiceId: invoiceId,
              paymentTransactionId: paymentId,
              managerScoped: true,
            ),
          );
        }
      }
      for (final entry in contractDocs.entries) {
        final data = entry.value;
        final contractId = entry.key;
        final createdAt = data['created_at'];
        final status = data['contract_status'];
        if (createdAt is! Timestamp || status is! String) continue;
        final createdId = '${contractId}_MANAGER_CONTRACT_CREATED';
        notifications.add(
          InAppNotification(
            id: createdId,
            type: InAppNotificationType.contractCreated,
            title: 'Hợp đồng mới',
            body: 'Một hợp đồng mới đã được tạo trong nhà trọ được phân công.',
            createdAt: createdAt.toDate(),
            isRead: readIds.contains(createdId),
            contractId: contractId,
            managerScoped: true,
          ),
        );
        if (status == 'ENDED' && data['updated_at'] is Timestamp) {
          final endedId = '${contractId}_MANAGER_CONTRACT_ENDED';
          notifications.add(
            InAppNotification(
              id: endedId,
              type: InAppNotificationType.contractEnded,
              title: 'Hợp đồng đã kết thúc',
              body: 'Trạng thái hợp đồng trong nhà trọ đã được cập nhật.',
              createdAt: (data['updated_at'] as Timestamp).toDate(),
              isRead: readIds.contains(endedId),
              contractId: contractId,
              managerScoped: true,
            ),
          );
        }
      }
      for (final entry in docs.entries) {
        try {
          final notification = _mapData(entry.key, entry.value);
          notifications.add(
            notification.managerScoped
                ? InAppNotification(
                    id: notification.id,
                    type: notification.type,
                    title: notification.title,
                    body: notification.body,
                    createdAt: notification.createdAt,
                    isRead: readIds.contains(notification.id),
                    invoiceId: notification.invoiceId,
                    paymentTransactionId: notification.paymentTransactionId,
                    maintenanceRequestId: notification.maintenanceRequestId,
                    contractId: notification.contractId,
                    managerScoped: true,
                  )
                : notification,
          );
        } on FormatException {
          // Unknown notification types belong to another app role.
        }
      }
      notifications.removeWhere((item) => hiddenIds.contains(item.id));
      notifications.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      controller.add(List.unmodifiable(notifications));
    }

    void replacePropertyQueries(Map<String, dynamic> data) {
      docs.removeWhere(
        (_, value) =>
            value['recipient_role'] == 'MANAGER' &&
            value['recipient_property_id'] is String,
      );
      for (final subscription in propertySubscriptions) {
        unawaited(subscription.cancel());
        subscriptions.remove(subscription);
      }
      propertySubscriptions.clear();
      maintenanceDocs.clear();
      invoiceDocs.clear();
      contractDocs.clear();
      final propertyIds = (data['property_ids'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .where((id) => id.isNotEmpty && !id.contains('/'))
          .toSet();
      final permissions = (data['permissions'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toSet();
      final assignmentActive =
          data['status'] == 'ACTIVE' && data['account_status'] == 'ACTIVE';
      if (!assignmentActive) propertyIds.clear();
      for (final propertyId in propertyIds) {
        if (permissions.contains('maintenance')) {
          final maintenanceSubscription = _db
              .collection('MaintenanceRequests')
              .where('property_id', isEqualTo: propertyId)
              .where('owner_id', isEqualTo: data['owner_id'])
              .snapshots()
              .listen(
                (snapshot) {
                  for (final request in snapshot.docs) {
                    maintenanceDocs[request.id] = request.data();
                  }
                  emit();
                },
                onError: (Object error, StackTrace stackTrace) {
                  if (!isStopped()) controller.addError(error, stackTrace);
                },
              );
          propertySubscriptions.add(maintenanceSubscription);
          subscriptions.add(maintenanceSubscription);
        }
        if (permissions.contains('bills')) {
          final invoiceSubscription = _db
              .collection('Invoices')
              .where('property_id', isEqualTo: propertyId)
              .where('owner_id', isEqualTo: data['owner_id'])
              .where(
                'invoice_status',
                whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID', 'OVERDUE'],
              )
              .snapshots()
              .listen(
                (snapshot) {
                  for (final invoice in snapshot.docs) {
                    invoiceDocs[invoice.id] = invoice.data();
                  }
                  emit();
                },
                onError: (Object error, StackTrace stackTrace) {
                  if (!isStopped()) controller.addError(error, stackTrace);
                },
              );
          propertySubscriptions.add(invoiceSubscription);
          subscriptions.add(invoiceSubscription);
        }
        if (permissions.contains('contracts')) {
          final contractSubscription = _db
              .collection('Contracts')
              .where('property_id', isEqualTo: propertyId)
              .where('owner_id', isEqualTo: data['owner_id'])
              .snapshots()
              .listen(
                (snapshot) {
                  for (final contract in snapshot.docs) {
                    contractDocs[contract.id] = contract.data();
                  }
                  emit();
                },
                onError: (Object error, StackTrace stackTrace) {
                  if (!isStopped()) controller.addError(error, stackTrace);
                },
              );
          propertySubscriptions.add(contractSubscription);
          subscriptions.add(contractSubscription);
        }
        for (final permission in permissions.intersection(
          _managerPermissions,
        )) {
          final subscription = _db
              .collection('Notifications')
              .where('recipient_role', isEqualTo: 'MANAGER')
              .where('recipient_property_id', isEqualTo: propertyId)
              .where('required_permission', isEqualTo: permission)
              .where('owner_id', isEqualTo: data['owner_id'])
              .snapshots()
              .listen(
                (snapshot) {
                  for (final doc in snapshot.docs) {
                    docs[doc.id] = doc.data();
                  }
                  emit();
                },
                onError: (Object error, StackTrace stackTrace) {
                  if (!isStopped()) controller.addError(error, stackTrace);
                },
              );
          propertySubscriptions.add(subscription);
          subscriptions.add(subscription);
        }
      }
    }

    final personal = _db
        .collection('Notifications')
        .where('recipient_manager_id', isEqualTo: user.uid)
        .where('recipient_role', isEqualTo: 'MANAGER')
        .where('notification_type', isEqualTo: 'MANAGER_ASSIGNMENT_UPDATED')
        .where('owner_id', isEqualTo: managerData['owner_id'])
        .snapshots()
        .listen(
          (snapshot) {
            for (final doc in snapshot.docs) {
              docs[doc.id] = doc.data();
            }
            emit();
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!isStopped()) controller.addError(error, stackTrace);
          },
        );
    subscriptions.add(personal);
    final readStates = _db
        .collection('ManagerNotificationReads')
        .doc(user.uid)
        .collection('items')
        .where('manager_id', isEqualTo: user.uid)
        .where('is_read', isEqualTo: true)
        .snapshots()
        .listen(
          (snapshot) {
            readIds
              ..clear()
              ..addAll(snapshot.docs.map((doc) => doc.id));
            hiddenIds
              ..clear()
              ..addAll(
                snapshot.docs
                    .where(
                      (doc) => (doc.data()['source_status'] as String? ?? '')
                          .startsWith('HIDDEN:'),
                    )
                    .map((doc) => doc.id),
              );
            emit();
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!isStopped()) controller.addError(error, stackTrace);
          },
        );
    subscriptions.add(readStates);
    final assignment = _db.collection('ManagerAssignments').doc(user.uid);
    final assignmentChanges = assignment.snapshots().listen(
      (snapshot) {
        if (!snapshot.exists) {
          docs.clear();
          replacePropertyQueries(const <String, dynamic>{
            'status': 'REVOKED',
            'account_status': 'REVOKED',
            'property_ids': <String>[],
            'permissions': <String>[],
          });
          emit();
          return;
        }
        replacePropertyQueries(snapshot.data() ?? const <String, dynamic>{});
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!isStopped()) controller.addError(error, stackTrace);
      },
    );
    subscriptions.add(assignmentChanges);
    replacePropertyQueries(managerData);
    emit();
  }

  @override
  Stream<List<InAppNotification>> watchNotifications() =>
      _notificationsForSession();

  @override
  Stream<int> watchUnreadCount() => _notificationsForSession().map(
    (notifications) => notifications.where((item) => !item.isRead).length,
  );

  @override
  Future<void> markRead(String notificationId) async {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('Vui lòng đăng nhập và xác minh email trước.');
    }
    final userDocumentId = await _userDocumentId(user.uid);
    if (_auth.currentUser?.uid != user.uid) {
      throw StateError('Phiên đăng nhập đã kết thúc.');
    }
    final marker = '_MANAGER_MAINTENANCE_';
    final markerIndex = notificationId.lastIndexOf(marker);
    if (markerIndex > 0) {
      final requestId = notificationId.substring(0, markerIndex);
      final suffix = notificationId.substring(markerIndex + marker.length);
      if (requestId.contains('/') || suffix.isEmpty) {
        throw StateError('Không tìm thấy thông báo của tài khoản hiện tại.');
      }
      await _db
          .collection('ManagerNotificationReads')
          .doc(user.uid)
          .collection('items')
          .doc(notificationId)
          .set({
            'notification_id': notificationId,
            'manager_id': user.uid,
            'is_read': true,
            'read_at': FieldValue.serverTimestamp(),
            'source_collection': 'MaintenanceRequests',
            'source_id': requestId,
            'source_status': suffix == 'REQUEST_CREATED' ? 'PENDING' : suffix,
          });
      if (_auth.currentUser?.uid != user.uid) {
        throw StateError('Phiên đăng nhập đã kết thúc.');
      }
      return;
    }
    final invoicePaymentMarker = '_MANAGER_INVOICE_PAYMENT_';
    final invoicePaymentIndex = notificationId.lastIndexOf(
      invoicePaymentMarker,
    );
    if (invoicePaymentIndex > 0) {
      final invoiceId = notificationId.substring(0, invoicePaymentIndex);
      final transactionId = notificationId.substring(
        invoicePaymentIndex + invoicePaymentMarker.length,
      );
      if (invoiceId.contains('/') || transactionId.isEmpty) {
        throw StateError('Không tìm thấy thông báo của tài khoản hiện tại.');
      }
      await _writeManagerReadState(
        user.uid,
        notificationId,
        sourceCollection: 'Invoices',
        sourceId: invoiceId,
        sourceStatus: transactionId,
      );
      return;
    }
    final invoiceIssuedMarker = '_MANAGER_INVOICE_ISSUED';
    if (notificationId.endsWith(invoiceIssuedMarker)) {
      final invoiceId = notificationId.substring(
        0,
        notificationId.length - invoiceIssuedMarker.length,
      );
      if (invoiceId.contains('/') || invoiceId.isEmpty) {
        throw StateError('Không tìm thấy thông báo của tài khoản hiện tại.');
      }
      await _writeManagerReadState(
        user.uid,
        notificationId,
        sourceCollection: 'Invoices',
        sourceId: invoiceId,
        sourceStatus: 'ISSUED',
      );
      return;
    }
    final contractCreatedMarker = '_MANAGER_CONTRACT_CREATED';
    final contractEndedMarker = '_MANAGER_CONTRACT_ENDED';
    final contractMarker = notificationId.endsWith(contractEndedMarker)
        ? contractEndedMarker
        : notificationId.endsWith(contractCreatedMarker)
        ? contractCreatedMarker
        : null;
    if (contractMarker != null) {
      final contractId = notificationId.substring(
        0,
        notificationId.length - contractMarker.length,
      );
      if (contractId.contains('/') || contractId.isEmpty) {
        throw StateError('Không tìm thấy thông báo của tài khoản hiện tại.');
      }
      await _writeManagerReadState(
        user.uid,
        notificationId,
        sourceCollection: 'Contracts',
        sourceId: contractId,
        sourceStatus: contractMarker == contractEndedMarker
            ? 'ENDED'
            : 'CREATED',
      );
      return;
    }
    final reference = _db.collection('Notifications').doc(notificationId);
    final current = await reference.get();
    final data = current.data();
    if (_auth.currentUser?.uid != user.uid ||
        (data?['recipient_user_id'] != userDocumentId &&
            data?['recipient_manager_id'] != user.uid)) {
      throw StateError('Không tìm thấy thông báo của tài khoản hiện tại.');
    }
    if (data?['recipient_role'] == 'MANAGER' &&
        data?['recipient_property_id'] is String) {
      await _db
          .collection('ManagerNotificationReads')
          .doc(user.uid)
          .collection('items')
          .doc(notificationId)
          .set({
            'notification_id': notificationId,
            'manager_id': user.uid,
            'is_read': true,
            'read_at': FieldValue.serverTimestamp(),
            'source_collection': 'Notifications',
            'source_id': notificationId,
            'source_status': '',
          });
      if (_auth.currentUser?.uid != user.uid) {
        throw StateError('Phiên đăng nhập đã kết thúc.');
      }
      return;
    }
    await reference.update({
      'is_read': true,
      'read_at': FieldValue.serverTimestamp(),
    });
    if (_auth.currentUser?.uid != user.uid) {
      throw StateError('Phiên đăng nhập đã kết thúc.');
    }
  }

  @override
  Future<void> hide(String notificationId) async {
    final api = _lifecycleApi;
    if (api == null) {
      throw StateError('Hybrid Backend chưa được cấu hình để ẩn thông báo.');
    }
    await api.hideNotification(notificationId);
  }

  @override
  Future<void> markReadMany(List<String> notificationIds) =>
      _runNotificationBatch(notificationIds, markRead);

  @override
  Future<void> hideMany(List<String> notificationIds) =>
      _runNotificationBatch(notificationIds, hide);

  Future<void> _runNotificationBatch(
    List<String> notificationIds,
    Future<void> Function(String) operation,
  ) async {
    final ids = notificationIds.toSet().toList(growable: false);
    if (ids.length > 5000 || ids.any((id) => id.isEmpty || id.contains('/'))) {
      throw const FormatException('Phạm vi thao tác thông báo không hợp lệ.');
    }
    var completed = 0;
    var failed = 0;
    // Each individual operation retains the existing Owner/Tenant recipient
    // check or the Manager-scoped marker and Backend authorization. Bounded
    // chunks avoid oversized Firestore/API bursts. Successful operations are
    // not rolled back if another item fails; the live stream is authoritative
    // and retrying the remaining items is safe.
    for (var start = 0; start < ids.length; start += 10) {
      final end = start + 10 < ids.length ? start + 10 : ids.length;
      final results = await Future.wait(
        ids.sublist(start, end).map((id) async {
          try {
            await operation(id);
            return true;
          } catch (_) {
            return false;
          }
        }),
      );
      completed += results.where((success) => success).length;
      failed += results.length - results.where((success) => success).length;
    }
    if (failed > 0) {
      throw NotificationBatchException(completed: completed, failed: failed);
    }
  }

  Future<void> _writeManagerReadState(
    String managerId,
    String notificationId, {
    required String sourceCollection,
    required String sourceId,
    required String sourceStatus,
  }) async {
    await _db
        .collection('ManagerNotificationReads')
        .doc(managerId)
        .collection('items')
        .doc(notificationId)
        .set({
          'notification_id': notificationId,
          'manager_id': managerId,
          'is_read': true,
          'read_at': FieldValue.serverTimestamp(),
          'source_collection': sourceCollection,
          'source_id': sourceId,
          'source_status': sourceStatus,
        });
    if (_auth.currentUser?.uid != managerId) {
      throw StateError('Phiên đăng nhập đã kết thúc.');
    }
  }

  InAppNotification _map(QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      _mapData(doc.id, doc.data());

  InAppNotification _mapData(String id, Map<String, dynamic> data) {
    final type = data['notification_type'];
    final createdAt = data['created_at'];
    final notificationType = switch (type) {
      'INVOICE_ISSUED' => InAppNotificationType.invoiceIssued,
      'INVOICE_PAYMENT_RECEIVED' =>
        InAppNotificationType.invoicePaymentReceived,
      'MAINTENANCE_REQUEST_CREATED' =>
        InAppNotificationType.maintenanceRequestCreated,
      'MAINTENANCE_STATUS_UPDATED' =>
        InAppNotificationType.maintenanceStatusUpdated,
      'MANAGER_ASSIGNMENT_UPDATED' =>
        InAppNotificationType.managerAssignmentUpdated,
      'MANAGER_MAINTENANCE_REQUEST_CREATED' =>
        InAppNotificationType.maintenanceRequestCreated,
      'MANAGER_MAINTENANCE_STATUS_UPDATED' =>
        InAppNotificationType.maintenanceStatusUpdated,
      'MANAGER_INVOICE_ISSUED' => InAppNotificationType.invoiceIssued,
      'MANAGER_INVOICE_PAYMENT_RECEIVED' =>
        InAppNotificationType.invoicePaymentReceived,
      'MANAGER_CONTRACT_CREATED' => InAppNotificationType.contractCreated,
      'MANAGER_CONTRACT_ENDED' => InAppNotificationType.contractEnded,
      'CONTRACT_TERMINATED' => InAppNotificationType.contractEnded,
      _ => null,
    };
    final invoiceId = data['invoice_id'];
    final paymentTransactionId = data['payment_transaction_id'];
    final maintenanceRequestId = data['maintenance_request_id'];
    final managerScoped =
        data['recipient_role'] == 'MANAGER' &&
        data['recipient_property_id'] is String;
    if (notificationType == null ||
        createdAt is! Timestamp ||
        data['title'] is! String ||
        data['body'] is! String ||
        (!managerScoped && data['is_read'] is! bool) ||
        ((notificationType == InAppNotificationType.invoiceIssued ||
                notificationType ==
                    InAppNotificationType.invoicePaymentReceived) &&
            (invoiceId is! String || invoiceId.isEmpty)) ||
        (notificationType == InAppNotificationType.invoicePaymentReceived &&
            (paymentTransactionId is! String ||
                paymentTransactionId.isEmpty)) ||
        (notificationType != InAppNotificationType.invoiceIssued &&
            notificationType != InAppNotificationType.invoicePaymentReceived &&
            notificationType !=
                InAppNotificationType.managerAssignmentUpdated &&
            notificationType != InAppNotificationType.contractCreated &&
            notificationType != InAppNotificationType.contractEnded &&
            (maintenanceRequestId is! String ||
                maintenanceRequestId.isEmpty))) {
      throw FormatException('Thông báo $id không đúng schema.');
    }
    return InAppNotification(
      id: id,
      type: notificationType,
      title: data['title'] as String,
      body: data['body'] as String,
      createdAt: createdAt.toDate(),
      isRead: managerScoped ? false : data['is_read'] as bool,
      invoiceId: invoiceId is String ? invoiceId : null,
      paymentTransactionId: paymentTransactionId is String
          ? paymentTransactionId
          : null,
      maintenanceRequestId: maintenanceRequestId is String
          ? maintenanceRequestId
          : null,
      contractId: data['contract_id'] is String
          ? data['contract_id'] as String
          : null,
      managerScoped: managerScoped,
    );
  }
}

class NotificationBatchException implements Exception {
  const NotificationBatchException({
    required this.completed,
    required this.failed,
  });
  final int completed;
  final int failed;

  @override
  String toString() =>
      'Đã cập nhật $completed thông báo; $failed thông báo chưa xử lý được. Vui lòng kiểm tra lại danh sách rồi thử lại.';
}
