import '../../domain/entities/room_records.dart';
import '../../domain/repositories/room_repository.dart';
import '../../domain/entities/room_utility_billing_config.dart';
import '../datasources/firestore_room_data_source.dart';
import '../../../lifecycle/data/lifecycle_api_data_source.dart';

class FirestoreRoomRepository implements RoomRepository {
  FirestoreRoomRepository(this._dataSource, [this._lifecycleApi]);

  final FirestoreRoomDataSource _dataSource;
  final LifecycleApiDataSource? _lifecycleApi;

  @override
  Future<RoomInventory> getInventory() => _dataSource.getInventory();

  @override
  Future<RoomDetail?> getRoomDetail(String roomId) async {
    final detail = (await getInventory()).detailFor(roomId);
    if (detail == null) return null;
    final tenancy = await _dataSource.loadTenancy(detail);
    return _dataSource.loadUtilityReadings(tenancy);
  }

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
  }) => _dataSource.addRoom(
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
  Future<void> updateRoom(RoomRecord room) => _dataSource.updateRoom(room);

  @override
  Future<void> updateRoomStatus(RoomRecord room, RoomStatus status) =>
      _dataSource.updateRoomStatus(room, status);

  @override
  Future<RoomRemovalAction> removeRoom(
    String roomId, {
    required bool archive,
  }) async {
    final api = _lifecycleApi;
    if (api == null) {
      throw StateError('Hybrid Backend chưa được cấu hình cho thao tác phòng.');
    }
    final action = archive
        ? await api.archiveRoom(roomId)
        : await api.deleteRoom(roomId);
    return switch (action) {
      'DELETED' => RoomRemovalAction.deleted,
      'ARCHIVED' => RoomRemovalAction.archived,
      _ => throw const FormatException('Kết quả xử lý phòng không hợp lệ.'),
    };
  }

  @override
  Future<void> deleteUtilityReading({
    required String propertyId,
    required String readingId,
  }) async {
    final api = _lifecycleApi;
    if (api == null) {
      throw StateError(
        'Hybrid Backend chưa được cấu hình cho thao tác chỉ số.',
      );
    }
    final action = await api.deleteUtilityReading(
      propertyId: propertyId,
      readingId: readingId,
    );
    if (action != 'DELETED' && action != 'NOT_FOUND') {
      throw const FormatException('Kết quả xử lý chỉ số không hợp lệ.');
    }
  }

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
    int? initialElectricityPreviousReading,
    int? initialWaterPreviousReading,
    DateTime? periodStart,
    bool recordElectricity = true,
    bool recordWater = true,
  }) => _dataSource.addUtilityReading(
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
