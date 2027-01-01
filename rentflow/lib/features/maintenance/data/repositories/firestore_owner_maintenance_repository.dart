import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/owner_repair_request.dart';
import '../../domain/repositories/owner_maintenance_repository.dart';
import '../datasources/firestore_owner_maintenance_data_source.dart';
import '../models/owner_repair_request_model.dart';

class FirestoreOwnerMaintenanceRepository
    implements OwnerMaintenanceRepository {
  const FirestoreOwnerMaintenanceRepository(this._dataSource);

  final FirestoreOwnerMaintenanceDataSource _dataSource;

  @override
  Future<OwnerRepairDirectory> getDirectory() async {
    final source = await _dataSource.loadDirectory();
    final properties = <String, Map<String, dynamic>>{
      for (final document in source.properties)
        if (document.data()['owner_id'] == source.ownerId)
          document.id: document.data(),
    };
    final rooms = <String, Map<String, dynamic>>{
      for (final document in source.rooms) document.id: document.data(),
    };
    final tenants = <String, List<Map<String, dynamic>>>{};
    for (final document in source.tenants) {
      final data = document.data();
      final id = data['tenant_id'];
      if (data['owner_id'] == source.ownerId && id is String && id.isNotEmpty) {
        tenants.putIfAbsent(id, () => []).add(data);
      }
    }

    final requests = source.requests.map((document) {
      final data = document.data();
      final propertyId = _requiredReference(data, 'property_id');
      final property = properties[propertyId];
      if (property == null) {
        throw const OwnerRepairException(
          'Yêu cầu tham chiếu nhà trọ ngoài phạm vi tài khoản.',
        );
      }
      return _mapRequest(
        documentId: document.id,
        data: data,
        propertyId: propertyId,
        property: property,
        room: rooms[_requiredReference(data, 'room_id')],
        tenants: tenants,
      );
    }).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return OwnerRepairDirectory(
      requests: requests,
      properties: [
        for (final document in source.properties)
          if (document.data()['owner_id'] == source.ownerId)
            (
              id: document.id,
              name: _displayValue(
                document.data()['property_name'],
                'Nhà trọ chưa có tên',
              ),
            ),
      ],
    );
  }

  @override
  Future<OwnerRepairRequest?> getRequest(String requestId) async {
    final source = await _dataSource.getRequest(requestId);
    if (source == null) return null;

    final propertyData = source.property.data();
    if (!source.property.exists ||
        propertyData == null ||
        propertyData['owner_id'] != source.ownerId) {
      throw const OwnerRepairException(
        'Không tìm thấy nhà trọ thuộc tài khoản hiện tại.',
      );
    }
    final requestData = source.request.data();
    if (requestData == null) return null;

    final roomData = source.room.data();
    if (source.room.exists && roomData?['property_id'] != source.property.id) {
      throw const OwnerRepairException(
        'Phòng được liên kết không thuộc nhà trọ của yêu cầu.',
      );
    }
    final tenantIndex = _tenantsByBusinessId(source.tenants, source.ownerId);
    return _mapRequest(
      documentId: source.request.id,
      data: requestData,
      propertyId: source.property.id,
      property: propertyData,
      room: roomData,
      tenants: tenantIndex,
    );
  }

  @override
  Future<void> updateStatus(
    String requestId,
    RepairStatus status, {
    String resolutionNote = '',
  }) => _dataSource.updateStatus(
    requestId,
    status,
    resolutionNote: resolutionNote,
  );

  OwnerRepairRequest _mapRequest({
    required String documentId,
    required Map<String, dynamic> data,
    required String propertyId,
    required Map<String, dynamic> property,
    required Map<String, dynamic>? room,
    required Map<String, List<Map<String, dynamic>>> tenants,
  }) {
    if (_requiredReference(data, 'property_id') != propertyId) {
      throw const OwnerRepairException(
        'Nhà trọ được liên kết không khớp với yêu cầu.',
      );
    }
    _requiredReference(data, 'room_id');
    if (room != null && room['property_id'] != propertyId) {
      throw const OwnerRepairException(
        'Phòng được liên kết không thuộc nhà trọ của yêu cầu.',
      );
    }
    final tenantId = _requiredReference(data, 'tenant_id');
    final tenantMatches = tenants[tenantId];
    final tenantName = tenantMatches?.length == 1
        ? _displayValue(tenantMatches!.single['full_name'], 'Chưa có họ tên')
        : 'Chưa tìm thấy hồ sơ người thuê';
    return OwnerRepairRequestModel.fromMap(
      documentId: documentId,
      data: data,
      tenantName: tenantName,
      roomCode: room == null
          ? 'Phòng chưa xác định'
          : _displayValue(room['room_number'], 'Phòng chưa có mã'),
      propertyName: _displayValue(
        property['property_name'],
        'Nhà trọ chưa có tên',
      ),
    );
  }

  Map<String, List<Map<String, dynamic>>> _tenantsByBusinessId(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
    String ownerId,
  ) {
    final tenants = <String, List<Map<String, dynamic>>>{};
    for (final document in documents) {
      final data = document.data();
      final id = data['tenant_id'];
      if (data['owner_id'] == ownerId && id is String && id.isNotEmpty) {
        tenants.putIfAbsent(id, () => []).add(data);
      }
    }
    return tenants;
  }

  String _requiredReference(Map<String, dynamic> data, String field) {
    final value = data[field];
    if (value is String && value.trim().isNotEmpty && !value.contains('/')) {
      return value.trim();
    }
    throw OwnerRepairException('Tham chiếu $field của yêu cầu không hợp lệ.');
  }

  String _displayValue(Object? value, String fallback) =>
      value is String && value.trim().isNotEmpty ? value.trim() : fallback;
}
