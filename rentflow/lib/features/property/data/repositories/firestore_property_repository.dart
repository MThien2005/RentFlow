import '../../../room/data/datasources/firestore_room_data_source.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../domain/entities/property_portfolio.dart';
import '../../domain/repositories/property_repository.dart';
import '../../../lifecycle/data/lifecycle_api_data_source.dart';

class FirestorePropertyRepository implements PropertyRepository {
  FirestorePropertyRepository(this._dataSource, [this._lifecycleApi]);

  final FirestoreRoomDataSource _dataSource;
  final LifecycleApiDataSource? _lifecycleApi;

  @override
  Future<PropertyPortfolio> getPortfolio() async =>
      PropertyPortfolio(await _dataSource.getProperties());

  @override
  Future<PropertyDetail?> getPropertyDetail(String propertyId) async =>
      (await getPortfolio()).detailFor(propertyId);

  @override
  Future<PropertyRecord> addProperty({
    required String name,
    required String address,
    required String ownerId,
    required int floorCount,
    required PropertyStatus status,
  }) => _dataSource.addProperty(
    name: name,
    address: address,
    floorCount: floorCount,
    status: status,
  );

  @override
  Future<void> updateProperty(PropertyRecord property) =>
      _dataSource.updateProperty(property);

  @override
  Future<PropertyRemovalAction> deleteProperty(String propertyId) async {
    final api = _lifecycleApi;
    if (api == null) {
      throw StateError(
        'Hybrid Backend chưa được cấu hình cho thao tác nhà trọ.',
      );
    }
    final action = await api.deleteProperty(propertyId);
    return switch (action) {
      'DELETED' => PropertyRemovalAction.deleted,
      'ARCHIVED' => PropertyRemovalAction.archived,
      _ => throw const FormatException('Kết quả xử lý nhà trọ không hợp lệ.'),
    };
  }
}
