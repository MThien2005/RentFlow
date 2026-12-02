import '../../../../features/assignment/domain/entities/manager_assignment.dart';
import '../../../../features/manager/dashboard/domain/entities/manager_access.dart';
import '../../../../features/service/domain/entities/service_records.dart';
import '../../../../features/service/domain/repositories/service_repository.dart';

class ManagerScopedServiceRepository implements ServiceRepository {
  const ManagerScopedServiceRepository(this._inner, this._access);

  final ServiceRepository _inner;
  final ManagerAccess _access;

  @override
  Future<ServiceCatalog> getCatalog() async {
    _access.require(ManagerPermission.bills);
    final catalog = await _inner.getCatalog();
    final properties = catalog.properties
        .where((property) => property.id == _access.propertyId)
        .toList();
    final roomIds = {
      for (final property in properties)
        for (final room in property.rooms) room.id,
    };
    return ServiceCatalog(
      properties: properties,
      services: catalog.services
          .where((service) => _appliesToAssignment(service, roomIds))
          .toList(),
    );
  }

  @override
  Future<ServiceItem?> getService(String serviceId) async {
    _access.require(ManagerPermission.bills);
    final service = await _inner.getService(serviceId);
    if (service == null) return null;
    final roomIds = await _assignedRoomIds();
    return _appliesToAssignment(service, roomIds) ? service : null;
  }

  @override
  Future<ServiceItem> saveService(ServiceItem service) async {
    _access.require(ManagerPermission.bills);
    if (service.scopeType == ServiceScopeType.entireSystem) {
      throw StateError('Manager không thể áp dụng dịch vụ toàn hệ thống.');
    }

    final catalog = await _inner.getCatalog();
    final rooms = {
      for (final property in catalog.properties)
        if (property.id == _access.propertyId)
          for (final room in property.rooms) room.id,
    };
    if (service.scopeType == ServiceScopeType.selectedProperties &&
        (service.propertyIds.isEmpty ||
            service.propertyIds.any((id) => id != _access.propertyId))) {
      throw StateError('Dịch vụ chỉ được áp dụng trong nhà trọ được giao.');
    }
    if (service.scopeType == ServiceScopeType.selectedRooms &&
        (service.roomIds.isEmpty ||
            service.roomIds.any((id) => !rooms.contains(id)))) {
      throw StateError('Dịch vụ có phòng ngoài phạm vi được giao.');
    }
    return _inner.saveService(service);
  }

  @override
  Future<ServiceItem> setStatus(String serviceId, ServiceStatus status) async {
    if (await getService(serviceId) == null) {
      throw StateError('Không tìm thấy dịch vụ trong nhà trọ được giao.');
    }
    return _inner.setStatus(serviceId, status);
  }

  Future<Set<String>> _assignedRoomIds() async {
    final catalog = await _inner.getCatalog();
    return {
      for (final property in catalog.properties)
        if (property.id == _access.propertyId)
          for (final room in property.rooms) room.id,
    };
  }

  bool _appliesToAssignment(ServiceItem service, Set<String> roomIds) =>
      switch (service.scopeType) {
        ServiceScopeType.entireSystem => true,
        ServiceScopeType.selectedProperties => service.propertyIds.contains(
          _access.propertyId,
        ),
        ServiceScopeType.selectedRooms => service.roomIds.any(roomIds.contains),
      };
}
