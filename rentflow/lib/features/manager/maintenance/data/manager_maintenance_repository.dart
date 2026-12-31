import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/auth/operation_context.dart';
import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../maintenance/data/models/owner_repair_request_model.dart';
import '../../../maintenance/domain/entities/owner_repair_request.dart';
import '../../../maintenance/domain/repositories/owner_maintenance_repository.dart';
import '../../dashboard/domain/entities/manager_access.dart';

/// Test-only/offline repository decorator. The application path uses the
/// Firestore implementation below whenever Firebase is initialized.
class ManagerScopedMaintenanceRepository implements OwnerMaintenanceRepository {
  const ManagerScopedMaintenanceRepository(this._inner, this._access);

  final OwnerMaintenanceRepository _inner;
  final ManagerAccess _access;

  @override
  Future<OwnerRepairDirectory> getDirectory() async {
    _access.require(ManagerPermission.maintenance);
    final directory = await _inner.getDirectory();
    return OwnerRepairDirectory(
      requests: directory.requests
          .where((request) => _access.owns(request.propertyId))
          .toList(),
      properties: directory.properties
          .where((property) => _access.owns(property.id))
          .toList(),
    );
  }

  @override
  Future<OwnerRepairRequest?> getRequest(String requestId) async {
    _access.require(ManagerPermission.maintenance);
    final request = await _inner.getRequest(requestId);
    return request != null && _access.owns(request.propertyId) ? request : null;
  }

  @override
  Future<void> updateStatus(
    String requestId,
    RepairStatus status, {
    String resolutionNote = '',
  }) async {
    if (await getRequest(requestId) == null) {
      throw const OwnerRepairException(
        'Yêu cầu không thuộc nhà trọ được phân công.',
      );
    }
    return _inner.updateStatus(
      requestId,
      status,
      resolutionNote: resolutionNote,
    );
  }
}

/// Manager view of the shared `MaintenanceRequests` documents.
///
/// OperationContext carries the assigned Owner and properties for client-side
/// checks. Firestore Rules independently resolve the live assignment on every
/// read/write, so revoking access takes effect without trusting this snapshot.
class ManagerMaintenanceRepository implements OwnerMaintenanceRepository {
  const ManagerMaintenanceRepository({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
    required ManagerAccess access,
  }) : _firestore = firestore,
       _auth = auth,
       _access = access;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final ManagerAccess _access;

  OperationContext _context() {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid != _access.assignment.id) {
      throw const OwnerRepairException('Phiên Manager đã thay đổi.');
    }
    try {
      return _access.operationContext(uid);
    } on Object {
      throw const OwnerRepairException(
        'Tài khoản Manager không còn quyền xử lý yêu cầu sửa chữa.',
      );
    }
  }

  @override
  Future<OwnerRepairDirectory> getDirectory() async {
    final context = _context();
    context.require(_access.propertyId, ManagerPermission.maintenance.name);
    try {
      final propertySnapshots = await Future.wait(
        context.propertyIds.map(
          (id) => _firestore.collection('Properties').doc(id).get(),
        ),
      );
      _ensureSession(context);
      final properties = <String, Map<String, dynamic>>{};
      for (final snapshot in propertySnapshots) {
        final data = snapshot.data();
        if (snapshot.exists && data?['owner_id'] == context.ownerUid) {
          properties[snapshot.id] = data!;
        }
      }
      if (properties.isEmpty) {
        return const OwnerRepairDirectory(requests: [], properties: []);
      }

      final results = await Future.wait(
        properties.keys.map((propertyId) async {
          final snapshots = await Future.wait([
            _firestore
                .collection('MaintenanceRequests')
                .where('property_id', isEqualTo: propertyId)
                .get(),
            _firestore
                .collection('Rooms')
                .where('property_id', isEqualTo: propertyId)
                .get(),
          ]);
          return (requests: snapshots[0], rooms: snapshots[1]);
        }),
      );
      _ensureSession(context);

      final roomData = <String, Map<String, dynamic>>{
        for (final result in results)
          for (final room in result.rooms.docs) room.id: room.data(),
      };
      final requestDocuments = results
          .expand((result) => result.requests.docs)
          .toList();
      final tenantNames = <String, String>{};
      await Future.wait(
        requestDocuments.map((snapshot) async {
          final tenantId = snapshot.data()['tenant_id'];
          if (tenantId is! String || tenantId.isEmpty) return;
          try {
            final tenant = await _firestore
                .collection('Tenants')
                .doc(tenantId)
                .get();
            if (tenant.exists &&
                tenant.data()?['owner_id'] == context.ownerUid &&
                tenant.data()?['tenant_id'] == tenantId) {
              tenantNames[tenantId] = _display(
                tenant.data()?['full_name'],
                'Người thuê',
              );
            }
          } on FirebaseException {
            // A legacy profile without a contract reference can still be shown
            // as a maintenance request, with the business name omitted.
          }
        }),
      );
      _ensureSession(context);
      final requests =
          requestDocuments
              .map(
                (snapshot) => _mapRequest(
                  snapshot.id,
                  snapshot.data(),
                  properties,
                  roomData,
                  tenantNames,
                ),
              )
              .toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return OwnerRepairDirectory(
        requests: requests,
        properties: [
          for (final entry in properties.entries)
            (
              id: entry.key,
              name: _display(
                entry.value['property_name'],
                'Nhà trọ chưa có tên',
              ),
            ),
        ],
      );
    } on FirebaseException catch (error) {
      throw OwnerRepairException(
        'Không thể tải yêu cầu sửa chữa: ${error.code}.',
      );
    }
  }

  @override
  Future<OwnerRepairRequest?> getRequest(String requestId) async {
    final context = _context();
    context.require(_access.propertyId, ManagerPermission.maintenance.name);
    _validateId(requestId);
    var readStage = 'yêu cầu';
    try {
      final request = await _firestore
          .collection('MaintenanceRequests')
          .doc(requestId)
          .get(const GetOptions(source: Source.server));
      _ensureSession(context);
      if (!request.exists) return null;
      final data = request.data()!;
      final propertyId = _required(data, 'property_id');
      if (!context.propertyIds.contains(propertyId)) {
        throw const OwnerRepairException(
          'Yêu cầu ngoài nhà trọ được phân công.',
        );
      }
      final roomId = _required(data, 'room_id');
      final tenantId = _required(data, 'tenant_id');
      readStage = 'nhà trọ';
      final propertySnapshot = await _firestore
          .collection('Properties')
          .doc(propertyId)
          .get(const GetOptions(source: Source.server));
      readStage = 'phòng';
      final roomSnapshot = await _firestore
          .collection('Rooms')
          .doc(roomId)
          .get(const GetOptions(source: Source.server));
      readStage = 'hồ sơ người thuê';
      final tenantSnapshot = await _firestore
          .collection('Tenants')
          .doc(tenantId)
          .get(const GetOptions(source: Source.server));
      final snapshots = [propertySnapshot, roomSnapshot, tenantSnapshot];
      _ensureSession(context);
      final property = snapshots[0].data();
      final room = snapshots[1].data();
      final tenant = snapshots[2].data();
      if (property == null ||
          property['owner_id'] != context.ownerUid ||
          room == null ||
          room['property_id'] != propertyId) {
        throw const OwnerRepairException('Dữ liệu yêu cầu không còn hợp lệ.');
      }
      return OwnerRepairRequestModel.fromMap(
        documentId: request.id,
        data: data,
        tenantName:
            tenant != null &&
                tenant['owner_id'] == context.ownerUid &&
                tenant['tenant_id'] == tenantId
            ? _display(tenant['full_name'], 'Chưa có họ tên')
            : 'Chưa tìm thấy hồ sơ người thuê',
        roomCode: _display(room['room_number'], 'Phòng chưa có mã'),
        propertyName: _display(
          property['property_name'],
          'Nhà trọ chưa có tên',
        ),
      );
    } on FirebaseException catch (error) {
      throw OwnerRepairException(
        'Không thể tải $readStage của yêu cầu: ${error.code}.',
      );
    }
  }

  @override
  Future<void> updateStatus(
    String requestId,
    RepairStatus status, {
    String resolutionNote = '',
  }) async {
    final context = _context();
    context.require(_access.propertyId, ManagerPermission.maintenance.name);
    _validateId(requestId);
    final note = resolutionNote.trim();
    if (note.length > 500) {
      throw const OwnerRepairException('Ghi chú xử lý tối đa 500 ký tự.');
    }
    final requestRef = _firestore
        .collection('MaintenanceRequests')
        .doc(requestId);
    final managerUid = context.actorUid;
    final nextStatus = OwnerRepairRequestModel.storageStatus(status);
    try {
      await _firestore.runTransaction<void>((transaction) async {
        _ensureSession(context);
        final current = await transaction.get(requestRef);
        final data = current.data();
        if (!current.exists ||
            data == null ||
            data['request_id'] != requestId) {
          throw const OwnerRepairException('Không tìm thấy yêu cầu sửa chữa.');
        }
        final propertyId = _required(data, 'property_id');
        context.require(propertyId, ManagerPermission.maintenance.name);
        final oldStatus = OwnerRepairRequestModel.statusFromStorage(
          _required(data, 'request_status'),
        );
        if (!OwnerRepairRequestModel.canTransition(oldStatus, status)) {
          throw const OwnerRepairException(
            'Yêu cầu đã được xử lý hoặc trạng thái không cho phép thao tác này.',
          );
        }
        final tenantId = _required(data, 'tenant_id');
        final tenantRef = _firestore.collection('Tenants').doc(tenantId);
        final tenantSnapshot = await transaction.get(tenantRef);
        final tenant = tenantSnapshot.data();
        if (tenant == null ||
            tenant['tenant_id'] != tenantId ||
            tenant['owner_id'] != context.ownerUid) {
          throw const OwnerRepairException('Không thể xác minh người thuê.');
        }
        final linkedUserId = tenant['user_id'];
        final isLinked =
            tenant['link_status'] == 'LINKED' &&
            linkedUserId is String &&
            linkedUserId.isNotEmpty;
        final notificationId = '${requestId}_MAINTENANCE_$nextStatus';
        final notificationRef = _firestore
            .collection('Notifications')
            .doc(notificationId);

        transaction.update(requestRef, {
          'request_status': nextStatus,
          'updated_at': FieldValue.serverTimestamp(),
          'resolution_note': note,
          'manager_id': managerUid,
          if (status == RepairStatus.completed)
            'completed_at': FieldValue.serverTimestamp(),
        });
        if (isLinked) {
          transaction.set(notificationRef, {
            'notification_id': notificationId,
            'notification_type': 'MAINTENANCE_STATUS_UPDATED',
            'recipient_user_id': linkedUserId,
            'recipient_role': 'TENANT',
            'owner_id': context.ownerUid,
            'tenant_id': tenantId,
            'maintenance_request_id': requestId,
            'title': 'Yêu cầu sửa chữa đã cập nhật',
            'body': _notificationBody(status),
            'is_read': false,
            'read_at': null,
            'created_at': FieldValue.serverTimestamp(),
          });
        }
      });
      _ensureSession(context);
    } on FirebaseException catch (error) {
      throw OwnerRepairException(
        error.code == 'permission-denied'
            ? 'Không thể cập nhật: quyền sửa chữa đã bị thu hồi hoặc yêu cầu ngoài phạm vi.'
            : 'Không thể cập nhật yêu cầu sửa chữa: ${error.code}.',
      );
    }
  }

  OwnerRepairRequest _mapRequest(
    String id,
    Map<String, dynamic> data,
    Map<String, Map<String, dynamic>> properties,
    Map<String, Map<String, dynamic>> rooms,
    Map<String, String> tenantNames,
  ) {
    final propertyId = _required(data, 'property_id');
    final property = properties[propertyId];
    final roomId = _required(data, 'room_id');
    final room = rooms[roomId];
    if (property == null ||
        property['owner_id'] != _access.assignment.ownerId ||
        room == null ||
        room['property_id'] != propertyId) {
      throw const OwnerRepairException(
        'Yêu cầu tham chiếu dữ liệu ngoài phạm vi.',
      );
    }
    return OwnerRepairRequestModel.fromMap(
      documentId: id,
      data: data,
      tenantName: tenantNames[_required(data, 'tenant_id')] ?? 'Người thuê',
      roomCode: _display(room['room_number'], 'Phòng chưa có mã'),
      propertyName: _display(property['property_name'], 'Nhà trọ chưa có tên'),
    );
  }

  void _ensureSession(OperationContext context) {
    if (_auth.currentUser?.uid != context.actorUid) {
      throw const OwnerRepairException('Phiên đăng nhập đã thay đổi.');
    }
  }

  String _required(Map<String, dynamic> data, String field) {
    final value = data[field];
    if (value is String && value.trim().isNotEmpty && !value.contains('/')) {
      return value.trim();
    }
    throw OwnerRepairException('Trường $field của yêu cầu không hợp lệ.');
  }

  void _validateId(String id) {
    if (id.trim().isEmpty || id.contains('/')) {
      throw const OwnerRepairException('Mã yêu cầu không hợp lệ.');
    }
  }

  String _display(Object? value, String fallback) =>
      value is String && value.trim().isNotEmpty ? value.trim() : fallback;

  String _notificationBody(RepairStatus status) => switch (status) {
    RepairStatus.inProgress => 'Người phụ trách đã tiếp nhận yêu cầu sửa chữa.',
    RepairStatus.completed => 'Yêu cầu sửa chữa đã hoàn thành.',
    RepairStatus.rejected => 'Yêu cầu sửa chữa đã bị từ chối.',
    RepairStatus.open => 'Yêu cầu sửa chữa đang chờ xử lý.',
    RepairStatus.cancelled => 'Người thuê đã hủy yêu cầu sửa chữa.',
  };
}
