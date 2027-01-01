import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../../room/domain/repositories/room_repository.dart';
import '../../dashboard/domain/entities/manager_access.dart';
import '../domain/repositories/manager_room_repository.dart';

/// Rooms of the assigned property, behind the `rooms` permission.
class ManagerScopedRoomRepository implements ManagerRoomRepository {
  const ManagerScopedRoomRepository(this._inner, this._access);

  final RoomRepository _inner;
  final ManagerAccess _access;

  @override
  Future<RoomInventory> getInventory() async {
    _access.require(ManagerPermission.rooms);
    final all = await _inner.getInventory();
    final rooms = [
      for (final room in all.rooms)
        if (_access.owns(room.propertyId)) room,
    ];
    final roomIds = {for (final room in rooms) room.id};
    return RoomInventory(
      properties: [
        for (final property in all.properties)
          if (_access.owns(property.id)) property,
      ],
      rooms: rooms,
      tenants: [
        for (final tenant in all.tenants)
          if (roomIds.contains(tenant.roomId)) tenant,
      ],
      contracts: [
        for (final contract in all.contracts)
          if (roomIds.contains(contract.roomId)) contract,
      ],
      invoices: [
        for (final invoice in all.invoices)
          if (roomIds.contains(invoice.roomId)) invoice,
      ],
      utilityReadings: [
        for (final reading in all.utilityReadings)
          if (roomIds.contains(reading.roomId)) reading,
      ],
      repairRequests: [
        for (final request in all.repairRequests)
          if (roomIds.contains(request.roomId)) request,
      ],
    );
  }

  @override
  Future<RoomDetail?> getRoomDetail(String roomId) async =>
      (await getInventory()).detailFor(roomId);

  @override
  Future<void> recordUtilityReading({
    required String roomId,
    required int electricityKwh,
    required int waterM3,
    required String note,
    required DateTime periodStart,
    int? initialElectricityPreviousReading,
    int? initialWaterPreviousReading,
  }) async {
    _access.require(ManagerPermission.utilityReadings);
    throw StateError('Ghi chỉ số cần kết nối Firestore.');
  }

  @override
  Future<void> deleteUtilityReading({
    required String propertyId,
    required String readingId,
  }) {
    _access.require(ManagerPermission.utilityReadings);
    if (!_access.owns(propertyId)) {
      throw StateError('Phòng nằm ngoài phạm vi được giao.');
    }
    return _inner.deleteUtilityReading(
      propertyId: propertyId,
      readingId: readingId,
    );
  }
}
