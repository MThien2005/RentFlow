import '../../domain/entities/service_records.dart';

class ServiceModel {
  const ServiceModel._();

  static ServiceItem fromMap({
    required String id,
    required Map<String, dynamic> data,
    required int activeRoomCount,
  }) {
    final name = data['service_name'];
    final price = data['price'];
    final description = data['description'];
    final unit = data['unit'];
    final billingType = switch (data['pricing_type']) {
      'FIXED' => ServiceBillingType.fixedPerRoom,
      'METERED' => ServiceBillingType.metered,
      'PER_USE' => ServiceBillingType.perUse,
      _ => throw const FormatException('Loại tính phí dịch vụ không hợp lệ.'),
    };
    final status = switch (data['service_status']) {
      'ACTIVE' => ServiceStatus.active,
      'PAUSED' => ServiceStatus.paused,
      _ => throw const FormatException('Trạng thái dịch vụ không hợp lệ.'),
    };
    final scope = switch (data['scope_type']) {
      'ENTIRE_SYSTEM' => ServiceScopeType.entireSystem,
      'SELECTED_PROPERTIES' => ServiceScopeType.selectedProperties,
      'SELECTED_ROOMS' => ServiceScopeType.selectedRooms,
      _ => throw const FormatException('Phạm vi dịch vụ không hợp lệ.'),
    };
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > 60 ||
        price is! int ||
        price < 0 ||
        description is! String ||
        description.length > 200 ||
        unit is! String ||
        unit.trim().isEmpty ||
        unit.length > 32) {
      throw const FormatException('Dữ liệu dịch vụ không hợp lệ.');
    }
    return ServiceItem(
      id: id,
      name: name,
      billingType: billingType,
      priceVnd: price,
      unit: unit,
      description: description,
      status: status,
      scopeType: scope,
      propertyIds: _stringList(data['property_ids']),
      roomIds: _stringList(data['room_ids']),
      invoicesCalculated: null,
      activeRoomCount: activeRoomCount,
    );
  }

  static Map<String, dynamic> toCreateMap({
    required ServiceItem service,
    required String ownerId,
    required List<String> propertyIds,
    required List<String> billingPropertyIds,
    required List<String> roomIds,
  }) => {
    'owner_id': ownerId,
    'created_by': ownerId,
    'service_name': service.name.trim(),
    'pricing_type': _billingType(service.billingType),
    'price': service.priceVnd,
    'unit': service.unit,
    'description': service.description.trim(),
    'service_status': _status(service.status),
    'scope_type': _scope(service.scopeType),
    'property_ids': propertyIds,
    'billing_property_ids': billingPropertyIds,
    'room_ids': roomIds,
  };

  static Map<String, dynamic> toUpdateMap(ServiceItem service) => {
    'service_name': service.name.trim(),
    'pricing_type': _billingType(service.billingType),
    'price': service.priceVnd,
    'unit': service.unit,
    'description': service.description.trim(),
    'service_status': _status(service.status),
  };

  static List<String> _stringList(Object? value) {
    if (value is! List || value.any((item) => item is! String)) {
      throw const FormatException('Phạm vi áp dụng dịch vụ không hợp lệ.');
    }
    return List.unmodifiable(value.cast<String>());
  }

  static String _billingType(ServiceBillingType type) => switch (type) {
    ServiceBillingType.fixedPerRoom => 'FIXED',
    ServiceBillingType.metered => 'METERED',
    ServiceBillingType.perUse => 'PER_USE',
  };

  static String _status(ServiceStatus status) =>
      status == ServiceStatus.active ? 'ACTIVE' : 'PAUSED';

  static String _scope(ServiceScopeType scope) => switch (scope) {
    ServiceScopeType.entireSystem => 'ENTIRE_SYSTEM',
    ServiceScopeType.selectedProperties => 'SELECTED_PROPERTIES',
    ServiceScopeType.selectedRooms => 'SELECTED_ROOMS',
  };
}
