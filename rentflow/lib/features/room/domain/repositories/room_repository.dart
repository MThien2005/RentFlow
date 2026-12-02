import '../entities/room_records.dart';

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
  });

  Future<void> updateRoom(RoomRecord room);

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
