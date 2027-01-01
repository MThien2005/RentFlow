import '../../../../room/domain/entities/room_records.dart';

abstract interface class ManagerRoomRepository {
  /// Inventory limited to the assigned property.
  Future<RoomInventory> getInventory();

  Future<RoomDetail?> getRoomDetail(String roomId);

  Future<void> recordUtilityReading({
    required String roomId,
    required int electricityKwh,
    required int waterM3,
    required String note,
    required DateTime periodStart,
    int? initialElectricityPreviousReading,
    int? initialWaterPreviousReading,
  });
  Future<void> deleteUtilityReading({
    required String propertyId,
    required String readingId,
  });
}
