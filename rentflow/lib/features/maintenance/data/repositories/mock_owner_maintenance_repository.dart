import '../../../room/domain/entities/room_records.dart';
import '../../../room/domain/repositories/room_repository.dart';
import '../../domain/entities/owner_repair_request.dart';
import '../../domain/repositories/owner_maintenance_repository.dart';

class MockOwnerMaintenanceRepository implements OwnerMaintenanceRepository {
  MockOwnerMaintenanceRepository({required RoomRepository roomRepository})
    : _roomRepository = roomRepository;

  final RoomRepository _roomRepository;

  @override
  Future<OwnerRepairDirectory> getDirectory() async {
    final inventory = await _roomRepository.getInventory();
    final requests = [
      for (final record in inventory.repairRequests)
        if (_build(record, inventory) case final request?) request,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return OwnerRepairDirectory(
      requests: requests,
      properties: [
        for (final property in inventory.properties)
          (id: property.id, name: property.name),
      ],
    );
  }

  @override
  Future<OwnerRepairRequest?> getRequest(String requestId) async {
    final inventory = await _roomRepository.getInventory();
    for (final record in inventory.repairRequests) {
      if (record.id == requestId) return _build(record, inventory);
    }
    return null;
  }

  @override
  Future<void> updateStatus(
    String requestId,
    RepairStatus status, {
    String resolutionNote = '',
  }) async {
    try {
      await _roomRepository.updateRepairStatus(requestId, status);
    } on StateError catch (error) {
      throw OwnerRepairException(error.message);
    }
  }

  OwnerRepairRequest? _build(RepairRequestRecord record, RoomInventory inv) {
    RoomRecord? room;
    for (final item in inv.rooms) {
      if (item.id == record.roomId) room = item;
    }
    if (room == null) return null;
    String propertyName = '';
    for (final item in inv.properties) {
      if (item.id == room.propertyId) propertyName = item.name;
    }
    String tenantName = 'Chưa có người thuê';
    for (final item in inv.tenants) {
      if (item.id == room.tenantId) tenantName = item.fullName;
    }
    return OwnerRepairRequest(
      id: record.id,
      tenantName: tenantName,
      roomId: room.id,
      roomCode: room.code,
      propertyId: room.propertyId,
      propertyName: propertyName,
      issueType: record.issueType,
      title: record.title,
      description: record.description.isEmpty
          ? record.title
          : record.description,
      status: record.status,
      createdAt: record.createdAt,
      updatedAt: record.updatedAt,
    );
  }
}
