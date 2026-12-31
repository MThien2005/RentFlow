import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/owner_repair_request.dart';
import '../models/owner_repair_request_model.dart';

typedef MaintenanceDocument = QueryDocumentSnapshot<Map<String, dynamic>>;

class OwnerMaintenanceDirectorySource {
  const OwnerMaintenanceDirectorySource({
    required this.ownerId,
    required this.properties,
    required this.requests,
    required this.rooms,
    required this.tenants,
  });

  final String ownerId;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> properties;
  final List<MaintenanceDocument> requests;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> rooms;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> tenants;
}

class OwnerMaintenanceDetailSource {
  const OwnerMaintenanceDetailSource({
    required this.ownerId,
    required this.request,
    required this.property,
    required this.room,
    required this.tenants,
  });

  final String ownerId;
  final DocumentSnapshot<Map<String, dynamic>> request;
  final DocumentSnapshot<Map<String, dynamic>> property;
  final DocumentSnapshot<Map<String, dynamic>> room;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> tenants;
}

class FirestoreOwnerMaintenanceDataSource {
  FirestoreOwnerMaintenanceDataSource(this._firestore, this._auth);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  static const _server = GetOptions(source: Source.server);

  Future<OwnerMaintenanceDirectorySource> loadDirectory() =>
      _operation('Tải danh sách yêu cầu sửa chữa', () async {
        final uid = _requireOwnerSession();
        final properties = await _firestore
            .collection('Properties')
            .where('owner_id', isEqualTo: uid)
            .get(_server);
        _checkSession(uid);

        final tenants = await _firestore
            .collection('Tenants')
            .where('owner_id', isEqualTo: uid)
            .get(_server);
        _checkSession(uid);

        final propertyData = await Future.wait(
          properties.docs.map((property) async {
            final results = await Future.wait([
              _firestore
                  .collection('MaintenanceRequests')
                  .where('property_id', isEqualTo: property.id)
                  .get(_server),
              _firestore
                  .collection('Rooms')
                  .where('property_id', isEqualTo: property.id)
                  .get(_server),
            ]);
            _checkSession(uid);
            return (requests: results[0], rooms: results[1]);
          }),
        );

        return OwnerMaintenanceDirectorySource(
          ownerId: uid,
          properties: properties.docs,
          requests: propertyData.expand((item) => item.requests.docs).toList(),
          rooms: propertyData.expand((item) => item.rooms.docs).toList(),
          tenants: tenants.docs,
        );
      });

  Future<OwnerMaintenanceDetailSource?> getRequest(String requestId) =>
      _operation('Tải chi tiết yêu cầu sửa chữa', () async {
        final uid = _requireOwnerSession();
        _validateDocumentId(requestId);
        final request = await _firestore
            .collection('MaintenanceRequests')
            .doc(requestId)
            .get(_server);
        _checkSession(uid);
        if (!request.exists) return null;
        final data = request.data()!;
        final propertyId = _requiredReference(data, 'property_id');
        final roomId = _requiredReference(data, 'room_id');

        final snapshots = await Future.wait([
          _firestore.collection('Properties').doc(propertyId).get(_server),
          _firestore.collection('Rooms').doc(roomId).get(_server),
          _firestore
              .collection('Tenants')
              .where('owner_id', isEqualTo: uid)
              .get(_server),
        ]);
        _checkSession(uid);
        return OwnerMaintenanceDetailSource(
          ownerId: uid,
          request: request,
          property: snapshots[0] as DocumentSnapshot<Map<String, dynamic>>,
          room: snapshots[1] as DocumentSnapshot<Map<String, dynamic>>,
          tenants: (snapshots[2] as QuerySnapshot<Map<String, dynamic>>).docs,
        );
      });

  Future<void> updateStatus(
    String requestId,
    RepairStatus status, {
    String resolutionNote = '',
  }) => _operation('Cập nhật trạng thái yêu cầu sửa chữa', () async {
    final uid = _requireOwnerSession();
    _validateDocumentId(requestId);
    final note = resolutionNote.trim();
    if (note.length > 500) {
      throw const OwnerRepairException('Ghi chú xử lý tối đa 500 ký tự.');
    }
    final ref = _firestore.collection('MaintenanceRequests').doc(requestId);
    final notificationStatus = OwnerRepairRequestModel.storageStatus(status);
    await _firestore.runTransaction<void>((transaction) async {
      _checkSession(uid);
      final current = await transaction.get(ref);
      _checkSession(uid);
      final data = current.data();
      if (!current.exists || data == null) {
        throw const OwnerRepairException('Không tìm thấy yêu cầu sửa chữa.');
      }
      if (data['request_id'] != requestId) {
        throw const OwnerRepairException(
          'Mã yêu cầu không khớp với tài liệu Firestore.',
        );
      }
      final currentStatus = OwnerRepairRequestModel.statusFromStorage(
        _requiredReference(data, 'request_status'),
      );
      if (!OwnerRepairRequestModel.canTransition(currentStatus, status)) {
        throw const OwnerRepairException(
          'Không thể chuyển yêu cầu từ trạng thái hiện tại sang trạng thái này.',
        );
      }

      final tenantId = _requiredReference(data, 'tenant_id');
      final tenantRef = _firestore.collection('Tenants').doc(tenantId);
      final tenant = await transaction.get(tenantRef);
      final tenantData = tenant.data();
      if (!tenant.exists || tenantData == null ||
          tenantData['owner_id'] != uid ||
          tenantData['tenant_id'] != tenantId) {
        throw const OwnerRepairException(
          'Không thể xác minh hồ sơ người thuê của yêu cầu.',
        );
      }
      final linkedUserId = tenantData['user_id'];
      final linked = tenantData['link_status'] == 'LINKED' &&
          linkedUserId is String && linkedUserId.isNotEmpty;
      final notificationRef = _firestore
          .collection('Notifications')
          .doc('${requestId}_MAINTENANCE_$notificationStatus');

      transaction.update(ref, {
        'request_status': OwnerRepairRequestModel.storageStatus(status),
        'updated_at': FieldValue.serverTimestamp(),
        'resolution_note': note,
        if (status == RepairStatus.completed)
          'completed_at': FieldValue.serverTimestamp(),
      });
      if (linked) {
        transaction.set(notificationRef, {
          'notification_id': notificationRef.id,
          'notification_type': 'MAINTENANCE_STATUS_UPDATED',
          'recipient_user_id': linkedUserId,
          'recipient_role': 'TENANT',
          'owner_id': uid,
          'tenant_id': tenantId,
          'maintenance_request_id': requestId,
          'title': 'Yêu cầu sửa chữa đã cập nhật',
          'body': switch (status) {
            RepairStatus.inProgress => 'Chủ nhà đã tiếp nhận yêu cầu sửa chữa.',
            RepairStatus.completed => 'Yêu cầu sửa chữa đã hoàn thành.',
            RepairStatus.rejected => 'Chủ nhà đã từ chối yêu cầu sửa chữa.',
            RepairStatus.open => 'Yêu cầu sửa chữa đang chờ xử lý.',
            RepairStatus.cancelled => 'Người thuê đã hủy yêu cầu.',
          },
          'is_read': false,
          'read_at': null,
          'created_at': FieldValue.serverTimestamp(),
        });
      }
    });
    _checkSession(uid);
  });

  String _requireOwnerSession() {
    final user = _auth.currentUser;
    if (user == null) {
      throw const OwnerRepairException(
        'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
      );
    }
    return user.uid;
  }

  void _checkSession(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw const OwnerRepairException(
        'Phiên đăng nhập đã thay đổi. Vui lòng tải lại yêu cầu.',
      );
    }
  }

  String _requiredReference(Map<String, dynamic> data, String field) {
    final value = data[field];
    if (value is String && value.trim().isNotEmpty && !value.contains('/')) {
      return value.trim();
    }
    throw OwnerRepairException('Tham chiếu $field của yêu cầu không hợp lệ.');
  }

  void _validateDocumentId(String value) {
    if (value.trim().isEmpty || value.contains('/')) {
      throw const OwnerRepairException('Mã yêu cầu không hợp lệ.');
    }
  }

  Future<T> _operation<T>(String operation, Future<T> Function() run) async {
    try {
      return await run();
    } on FirebaseException catch (error) {
      throw FirebaseException(
        plugin: error.plugin,
        code: error.code,
        message: '$operation: ${error.message ?? error.code}',
      );
    }
  }
}
