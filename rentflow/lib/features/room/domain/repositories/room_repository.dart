import '../entities/room_records.dart';
import '../entities/room_utility_billing_config.dart';

enum RoomRemovalAction { deleted, archived }

abstract interface class RoomRepository {
  Future<RoomInventory> getInventory();

  Future<RoomDetail?> getRoomDetail(String roomId);

  Future<RoomRecord> addRoom({
    required String code,
    required String propertyId,
    required int floor,
    required double areaSqm,
    required int rentVnd,
    required String type,
    RoomStatus status = RoomStatus.vacant,
    String note = '',
    RoomUtilityBillingConfig utilityBilling = const RoomUtilityBillingConfig(),
  });

  Future<void> updateRoom(RoomRecord room);

  Future<void> updateRoomStatus(RoomRecord room, RoomStatus status);
  Future<RoomRemovalAction> removeRoom(String roomId, {required bool archive});
  Future<void> deleteUtilityReading({
    required String propertyId,
    required String readingId,
  });

  Future<ContractRecord> createTenancy({
    required String roomId,
    required String fullName,
    required String phone,
    required int depositVnd,
  });

  Future<UtilityReadingRecord> addUtilityReading({
    required String roomId,
    required int electricityKwh,
    required int waterM3,
    required String note,
    int? initialElectricityPreviousReading,
    int? initialWaterPreviousReading,
    DateTime? periodStart,
    bool recordElectricity = true,
    bool recordWater = true,
  });

  Future<InvoiceRecord> createInvoice(
    String roomId, {
    String? billingPeriod,
    DateTime? dueDate,
    List<InvoiceChargeRecord> charges = const [],
  });

  Future<InvoiceRecord> markInvoicePaid(String invoiceId);

  Future<RepairRequestRecord> updateRepairStatus(
    String requestId,
    RepairStatus status,
  );

  Future<RepairRequestRecord> createRepairRequest({
    required String roomId,
    required String title,
  });
}
