import '../../../../room/domain/entities/room_records.dart';

abstract interface class ManagerRoomRepository {
  /// Inventory limited to the assigned property.
  Future<RoomInventory> getInventory();

  Future<RoomDetail?> getRoomDetail(String roomId);
}
