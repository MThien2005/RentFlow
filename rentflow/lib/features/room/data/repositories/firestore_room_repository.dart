import '../../domain/entities/room_records.dart';
import '../../domain/repositories/room_repository.dart';
import '../datasources/firestore_room_data_source.dart';

class FirestoreRoomRepository implements RoomRepository {
  FirestoreRoomRepository(this._dataSource);

  final FirestoreRoomDataSource _dataSource;

  @override
  Future<RoomInventory> getInventory() => _dataSource.getInventory();

  @override
  Future<RoomDetail?> getRoomDetail(String roomId) async =>
      (await getInventory()).detailFor(roomId);

  @override
  Future<RoomRecord> addRoom({
    required String code,
    required String propertyId,
    required int floor,
    required double areaSqm,
    required int rentVnd,
    required String type,
  }) => _dataSource.addRoom(
    code: code,
    propertyId: propertyId,
    floor: floor,
    areaSqm: areaSqm,
    rentVnd: rentVnd,
    type: type,
  );

  @override
  Future<void> updateRoom(RoomRecord room) => _dataSource.updateRoom(room);

  Never _unavailable() =>
      throw StateError('Chức năng này chưa kết nối dữ liệu thực.');

  @override
  Future<ContractRecord> createTenancy({
    required String roomId,
    required String fullName,
    required String phone,
    required int depositVnd,
  }) async => _unavailable();

  @override
  Future<UtilityReadingRecord> addUtilityReading({
    required String roomId,
    required int electricityKwh,
    required int waterM3,
    required String note,
  }) async => _unavailable();

  @override
  Future<InvoiceRecord> createInvoice(
    String roomId, {
    String? billingPeriod,
    DateTime? dueDate,
    List<InvoiceChargeRecord> charges = const [],
  }) async => _unavailable();

  @override
  Future<InvoiceRecord> markInvoicePaid(String invoiceId) async =>
      _unavailable();

  @override
  Future<RepairRequestRecord> updateRepairStatus(
    String requestId,
    RepairStatus status,
  ) async => _unavailable();

  @override
  Future<RepairRequestRecord> createRepairRequest({
    required String roomId,
    required String title,
  }) async => _unavailable();
}
