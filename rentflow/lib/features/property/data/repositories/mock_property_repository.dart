import '../../../room/data/datasources/mock_room_data_source.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../domain/entities/property_portfolio.dart';
import '../../domain/repositories/property_repository.dart';

class MockPropertyRepository implements PropertyRepository {
  MockPropertyRepository({required MockRoomDataSource dataSource})
    : _dataSource = dataSource;

  final MockRoomDataSource _dataSource;

  @override
  Future<PropertyPortfolio> getPortfolio() async =>
      PropertyPortfolio(_dataSource.getInventory());

  @override
  Future<PropertyDetail?> getPropertyDetail(String propertyId) async =>
      PropertyPortfolio(_dataSource.getInventory()).detailFor(propertyId);

  @override
  Future<PropertyRecord> addProperty({
    required String name,
    required String address,
    required String ownerId,
    required int floorCount,
    required PropertyStatus status,
  }) async => _dataSource.addProperty(
    name: name,
    address: address,
    ownerId: ownerId,
    floorCount: floorCount,
    status: status,
  );

  @override
  Future<void> updateProperty(PropertyRecord property) async =>
      _dataSource.updateProperty(property);

  @override
  Future<PropertyRemovalAction> deleteProperty(String propertyId) async {
    _dataSource.deleteProperty(propertyId);
    return PropertyRemovalAction.deleted;
  }
}
