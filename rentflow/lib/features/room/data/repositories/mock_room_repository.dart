import '../../domain/entities/room_records.dart';
import '../../domain/repositories/room_repository.dart';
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
  }) async => _dataSource.addRoom(
    code: code,
    propertyId: propertyId,
    floor: floor,
    areaSqm: areaSqm,
    rentVnd: rentVnd,
    type: type,
  );

  @override
  Future<void> updateRoom(RoomRecord room) async =>
      _dataSource.updateRoom(room);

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
  }) async => _dataSource.addUtilityReading(
    roomId: roomId,
    electricityKwh: electricityKwh,
    waterM3: waterM3,
    note: note,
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
