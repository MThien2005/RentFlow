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
    _access.require(ManagerPermission.services);
    final catalog = await _inner.getCatalog();
    final properties = catalog.properties
        .where((property) => _access.owns(property.id))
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
    _access.require(ManagerPermission.services);
    final service = await _inner.getService(serviceId);
    if (service == null) return null;
    final roomIds = await _assignedRoomIds();
    return _appliesToAssignment(service, roomIds) ? service : null;
  }

  @override
  Future<ServiceItem> saveService(ServiceItem service) async {
    _access.require(ManagerPermission.services);
    if (service.scopeType == ServiceScopeType.entireSystem) {
      throw StateError('Manager không thể áp dụng dịch vụ toàn hệ thống.');
    }

    final catalog = await _inner.getCatalog();
    final rooms = {
      for (final property in catalog.properties)
        if (_access.owns(property.id))
          for (final room in property.rooms) room.id,
    };
    if (service.scopeType == ServiceScopeType.selectedProperties &&
        (service.propertyIds.isEmpty ||
            service.propertyIds.any((id) => !_access.owns(id)))) {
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

  @override
  Future<String> removeOrArchiveService(String serviceId) async {
    _access.require(ManagerPermission.services);
    throw StateError('Manager không được xóa hoặc lưu trữ dịch vụ Owner.');
  }

  Future<Set<String>> _assignedRoomIds() async {
    final catalog = await _inner.getCatalog();
    return {
      for (final property in catalog.properties)
        if (_access.owns(property.id))
          for (final room in property.rooms) room.id,
    };
  }

  bool _appliesToAssignment(ServiceItem service, Set<String> roomIds) =>
      switch (service.scopeType) {
        ServiceScopeType.entireSystem => true,
        ServiceScopeType.selectedProperties =>
          service.propertyIds.contains(_access.propertyId) ||
              service.propertyIds.any(_access.owns),
        ServiceScopeType.selectedRooms => service.roomIds.any(roomIds.contains),
      };
}
