import '../../domain/entities/room_records.dart';
import '../../domain/repositories/room_repository.dart';
import '../../domain/entities/room_utility_billing_config.dart';
import '../datasources/mock_room_data_source.dart';

class MockRoomRepository implements RoomRepository {
  MockRoomRepository({MockRoomDataSource? dataSource})
    : _dataSource = dataSource ?? MockRoomDataSource();

  final MockRoomDataSource _dataSource;

  @override
  Future<RoomInventory> getInventory() async => _dataSource.getInventory();

  @override
  Future<RoomDetail?> getRoomDetail(String roomId) async =>
      _dataSource.getRoomDetail(roomId);

  @override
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
  }) async => _dataSource.addRoom(
    code: code,
    propertyId: propertyId,
    floor: floor,
    areaSqm: areaSqm,
    rentVnd: rentVnd,
    type: type,
    status: status,
    note: note,
    utilityBilling: utilityBilling,
  );

  @override
  Future<void> updateRoom(RoomRecord room) async =>
      _dataSource.updateRoom(room);

  @override
  Future<void> updateRoomStatus(RoomRecord room, RoomStatus status) async =>
      _dataSource.updateRoom(room.copyWith(status: status));

  @override
  Future<RoomRemovalAction> removeRoom(
    String roomId, {
    required bool archive,
  }) async {
    final detail = _dataSource.getInventory().detailFor(roomId);
    if (detail == null) throw StateError('Không tìm thấy phòng.');
    if (archive) return RoomRemovalAction.archived;
    if (detail.contract != null ||
        detail.invoices.isNotEmpty ||
        detail.utilityReadings.isNotEmpty ||
        detail.repairRequests.isNotEmpty) {
      throw StateError('Phòng có lịch sử và cần lưu trữ.');
    }
    _dataSource.deleteRoom(roomId);
    return RoomRemovalAction.deleted;
  }

  @override
  Future<void> deleteUtilityReading({
    required String propertyId,
    required String readingId,
  }) async {
    throw StateError('Xóa chỉ số cần Backend thật.');
  }

  @override
  Future<ContractRecord> createTenancy({
    required String roomId,
    required String fullName,
    required String phone,
    required int depositVnd,
  }) async => _dataSource.createTenancy(
    roomId: roomId,
    fullName: fullName,
    phone: phone,
    depositVnd: depositVnd,
  );

  @override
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
  }) async => _dataSource.addUtilityReading(
    roomId: roomId,
    electricityKwh: electricityKwh,
    waterM3: waterM3,
    note: note,
    initialElectricityPreviousReading: initialElectricityPreviousReading,
    initialWaterPreviousReading: initialWaterPreviousReading,
    periodStart: periodStart,
    recordElectricity: recordElectricity,
    recordWater: recordWater,
  );

  @override
  Future<InvoiceRecord> createInvoice(
    String roomId, {
    String? billingPeriod,
    DateTime? dueDate,
    List<InvoiceChargeRecord> charges = const [],
  }) async => _dataSource.createInvoice(
    roomId,
    billingPeriod: billingPeriod,
    dueDate: dueDate,
    charges: charges,
  );

  @override
  Future<InvoiceRecord> markInvoicePaid(String invoiceId) async =>
      _dataSource.markInvoicePaid(invoiceId);

  @override
  Future<RepairRequestRecord> updateRepairStatus(
    String requestId,
    RepairStatus status,
  ) async => _dataSource.updateRepairStatus(requestId, status);

  @override
  Future<RepairRequestRecord> createRepairRequest({
    required String roomId,
    required String title,
  }) async => _dataSource.createRepairRequest(roomId: roomId, title: title);
}
