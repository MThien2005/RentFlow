import '../../domain/entities/service_records.dart';

class MockServiceDataSource {
  final List<ServiceItem> _services = [
    const ServiceItem(
      id: 'service-electricity',
      name: 'Điện',
      billingType: ServiceBillingType.metered,
      priceVnd: 3500,
      unit: 'kWh',
      description: 'Tính theo chỉ số điện tiêu thụ hằng tháng.',
      status: ServiceStatus.active,
      scopeType: ServiceScopeType.entireSystem,
      propertyIds: [],
      roomIds: [],
      invoicesCalculated: 20,
    ),
    const ServiceItem(
      id: 'service-water',
      name: 'Nước',
      billingType: ServiceBillingType.metered,
      priceVnd: 15000,
      unit: 'm³',
      description: 'Tính theo chỉ số nước tiêu thụ hằng tháng.',
      status: ServiceStatus.active,
      scopeType: ServiceScopeType.selectedProperties,
      propertyIds: ['property-a', 'property-b'],
      roomIds: [],
      invoicesCalculated: 18,
    ),
    const ServiceItem(
      id: 'service-internet',
      name: 'Internet',
      billingType: ServiceBillingType.fixedPerRoom,
      priceVnd: 100000,
      unit: 'tháng',
      description: 'Phí internet tốc độ cao, ổn định.',
      status: ServiceStatus.active,
      scopeType: ServiceScopeType.selectedRooms,
      propertyIds: [],
      roomIds: ['room-a101', 'room-a203', 'room-b201'],
      invoicesCalculated: 3,
    ),
    const ServiceItem(
      id: 'service-cleaning',
      name: 'Vệ sinh',
      billingType: ServiceBillingType.fixedPerRoom,
      priceVnd: 30000,
      unit: 'tháng',
      description: 'Phí vệ sinh khu vực chung.',
      status: ServiceStatus.paused,
      scopeType: ServiceScopeType.entireSystem,
      propertyIds: [],
      roomIds: [],
      invoicesCalculated: 16,
    ),
  ];

  int _nextId = 1;

  List<ServiceItem> getServices() => List.unmodifiable(_services);

  ServiceItem? getService(String serviceId) {
    for (final service in _services) {
      if (service.id == serviceId) return service;
    }
    return null;
  }

  ServiceItem saveService(ServiceItem service) {
    final normalizedName = service.name.trim().toLowerCase();
    if (_services.any(
      (item) =>
          item.id != service.id &&
          item.name.trim().toLowerCase() == normalizedName,
    )) {
      throw StateError('Tên dịch vụ này đã tồn tại.');
    }

    if (service.id.isEmpty) {
      final created = ServiceItem(
        id: 'service-demo-${_nextId++}',
        name: service.name.trim(),
        billingType: service.billingType,
        priceVnd: service.priceVnd,
        unit: service.unit,
        description: service.description.trim(),
        status: service.status,
        scopeType: service.scopeType,
        propertyIds: List.unmodifiable(service.propertyIds),
        roomIds: List.unmodifiable(service.roomIds),
        invoicesCalculated: 0,
      );
      _services.add(created);
      return created;
    }

    final index = _services.indexWhere((item) => item.id == service.id);
    if (index < 0) throw StateError('Không tìm thấy dịch vụ cần cập nhật.');
    final updated = service.copyWith(
      name: service.name.trim(),
      description: service.description.trim(),
      propertyIds: List.unmodifiable(service.propertyIds),
      roomIds: List.unmodifiable(service.roomIds),
    );
    _services[index] = updated;
    return updated;
  }

  ServiceItem setStatus(String serviceId, ServiceStatus status) {
    final index = _services.indexWhere((service) => service.id == serviceId);
    if (index < 0) throw StateError('Không tìm thấy dịch vụ.');
    final updated = _services[index].copyWith(status: status);
    _services[index] = updated;
    return updated;
  }
}
