import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../room/data/datasources/firestore_room_data_source.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../dashboard/domain/entities/manager_access.dart';
import '../domain/repositories/manager_room_repository.dart';
import '../../../lifecycle/data/lifecycle_api_data_source.dart';

/// Firestore room reads for the Manager's assigned properties. Rules enforce
/// the same assignment and permission checks independently of this filter.
class FirestoreManagerRoomRepository implements ManagerRoomRepository {
  const FirestoreManagerRoomRepository(
    this._source,
    this._access,
    this._lifecycleApi,
  );

  final FirestoreRoomDataSource _source;
  final ManagerAccess _access;
  final LifecycleApiDataSource _lifecycleApi;

  @override
  Future<RoomInventory> getInventory() {
    if (!_access.canReadRoomRecords) {
      throw const ManagerException(
        'Bạn chưa được cấp quyền xem phòng hoặc chỉ số điện nước.',
      );
    }
    return _source.getInventoryForProperties(_access.propertyIds);
  }

  @override
  Future<RoomDetail?> getRoomDetail(String roomId) {
    if (!_access.canReadRoomRecords) {
      throw const ManagerException(
        'Bạn chưa được cấp quyền xem phòng hoặc chỉ số điện nước.',
      );
    }
    return _source
        .getManagerRoomDetail(
          roomId,
          _access.propertyIds,
          includeContracts: _access.can(ManagerPermission.contracts),
          includeTenants: _access.can(ManagerPermission.tenants),
        )
        .then((detail) async {
          if (detail == null ||
              !_access.canForProperty(
                ManagerPermission.utilityReadings,
                detail.property.id,
              )) {
            return detail;
          }
          return _source.loadUtilityReadings(detail);
        });
  }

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
    final detail = await getRoomDetail(roomId);
    if (detail == null) throw StateError('Không tìm thấy phòng.');
    if (!_access.canForProperty(
      ManagerPermission.utilityReadings,
      detail.property.id,
    )) {
      throw StateError('Bạn chưa được cấp quyền ghi chỉ số cho nhà trọ này.');
    }
    await _source.addUtilityReading(
      roomId: roomId,
      electricityKwh: electricityKwh,
      waterM3: waterM3,
      note: note,
      periodStart: periodStart,
      initialElectricityPreviousReading: initialElectricityPreviousReading,
      initialWaterPreviousReading: initialWaterPreviousReading,
    );
  }

  @override
  Future<void> deleteUtilityReading({
    required String propertyId,
    required String readingId,
  }) async {
    if (!_access.canForProperty(
      ManagerPermission.utilityReadings,
      propertyId,
    )) {
      throw StateError('Bạn chưa được cấp quyền ghi chỉ số cho nhà trọ này.');
    }
    final action = await _lifecycleApi.deleteUtilityReading(
      propertyId: propertyId,
      readingId: readingId,
    );
    if (action != 'DELETED' && action != 'NOT_FOUND') {
      throw const FormatException('Kết quả xử lý chỉ số không hợp lệ.');
    }
  }
}
