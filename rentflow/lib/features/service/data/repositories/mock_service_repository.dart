import '../../../room/domain/repositories/room_repository.dart';
import '../../domain/entities/service_records.dart';
import '../../domain/repositories/service_repository.dart';
import '../datasources/mock_service_data_source.dart';

class MockServiceRepository implements ServiceRepository {
  MockServiceRepository({
    required RoomRepository roomRepository,
    MockServiceDataSource? dataSource,
  }) : _roomRepository = roomRepository,
       _dataSource = dataSource ?? MockServiceDataSource();

  final RoomRepository _roomRepository;
  final MockServiceDataSource _dataSource;

  @override
  Future<ServiceCatalog> getCatalog() async {
    final inventory = await _roomRepository.getInventory();
    final properties = [
      for (final property in inventory.properties)
        ServicePropertyOption(
          id: property.id,
          name: property.name,
          rooms: [
            for (final room in inventory.rooms.where(
              (room) => room.propertyId == property.id,
            ))
              ServiceRoomOption(
                id: room.id,
                code: room.code,
                propertyId: room.propertyId,
              ),
          ],
        ),
    ];
    return ServiceCatalog(
      services: _dataSource.getServices(),
      properties: properties,
    );
  }

  @override
  Future<ServiceItem?> getService(String serviceId) async =>
      _dataSource.getService(serviceId);

  @override
  Future<ServiceItem> saveService(ServiceItem service) async =>
      _dataSource.saveService(service);

  @override
  Future<ServiceItem> setStatus(String serviceId, ServiceStatus status) async =>
      _dataSource.setStatus(serviceId, status);

  @override
  Future<String> removeOrArchiveService(String serviceId) async => 'ARCHIVED';
}
