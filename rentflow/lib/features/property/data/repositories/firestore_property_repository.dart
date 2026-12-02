import '../../../room/data/datasources/firestore_room_data_source.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../domain/entities/property_portfolio.dart';
import '../../domain/repositories/property_repository.dart';

class FirestorePropertyRepository implements PropertyRepository {
  FirestorePropertyRepository(this._dataSource);

  final FirestoreRoomDataSource _dataSource;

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
  Future<void> deleteProperty(String propertyId) =>
      Future.error(StateError('Chức năng xóa nhà trọ tạm thời chưa hỗ trợ.'));
}
