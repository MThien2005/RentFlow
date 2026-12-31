enum ServiceBillingType { fixedPerRoom, metered, perUse }

extension ServiceBillingTypeLabel on ServiceBillingType {
  String get label => switch (this) {
    ServiceBillingType.fixedPerRoom => 'Cố định theo phòng',
    ServiceBillingType.metered => 'Theo chỉ số tiêu thụ',
    ServiceBillingType.perUse => 'Theo số lượng sử dụng',
  };

  List<String> get units => switch (this) {
    ServiceBillingType.fixedPerRoom => const ['tháng', 'lần', 'người', 'phòng'],
    ServiceBillingType.metered => const ['kWh', 'm³'],
    ServiceBillingType.perUse => const ['lần', 'người', 'phòng'],
  };
}

enum ServiceStatus { active, paused }

extension ServiceStatusLabel on ServiceStatus {
  String get label =>
      this == ServiceStatus.active ? 'Đang áp dụng' : 'Tạm dừng';
}

enum ServiceScopeType { entireSystem, selectedProperties, selectedRooms }

extension ServiceScopeLabel on ServiceScopeType {
  String get label => switch (this) {
    ServiceScopeType.entireSystem => 'Toàn hệ thống',
    ServiceScopeType.selectedProperties => 'Toàn bộ nhà trọ',
    ServiceScopeType.selectedRooms => 'Phòng chỉ định',
  };

  String get description => switch (this) {
    ServiceScopeType.entireSystem =>
      'Áp dụng cho tất cả phòng của tất cả nhà trọ thuộc Owner.',
    ServiceScopeType.selectedProperties =>
      'Áp dụng cho tất cả phòng của nhà trọ được chọn.',
    ServiceScopeType.selectedRooms =>
      'Chỉ áp dụng cho những phòng được lựa chọn.',
  };
}

class ServiceRoomOption {
  const ServiceRoomOption({
    required this.id,
    required this.code,
    required this.propertyId,
  });

  final String id;
  final String code;
  final String propertyId;
}

class ServicePropertyOption {
  const ServicePropertyOption({
    required this.id,
    required this.name,
    required this.rooms,
  });

  final String id;
  final String name;
  final List<ServiceRoomOption> rooms;

  int get roomCount => rooms.length;
}

class ServiceCatalog {
  const ServiceCatalog({required this.services, required this.properties});

  final List<ServiceItem> services;
  final List<ServicePropertyOption> properties;
}

class ServiceDraft {
  const ServiceDraft({
    required this.name,
    required this.billingType,
    required this.priceVnd,
    required this.unit,
    required this.description,
  });

  final String name;
  final ServiceBillingType billingType;
  final int priceVnd;
  final String unit;
  final String description;
}

class ServiceItem {
  const ServiceItem({
    required this.id,
    required this.name,
    required this.billingType,
    required this.priceVnd,
    required this.unit,
    required this.description,
    required this.status,
    required this.scopeType,
    required this.propertyIds,
    required this.roomIds,
    required this.invoicesCalculated,
    this.activeRoomCount,
  });

  final String id;
  final String name;
  final ServiceBillingType billingType;
  final int priceVnd;
  final String unit;
  final String description;
  final ServiceStatus status;
  final ServiceScopeType scopeType;
  final List<String> propertyIds;
  final List<String> roomIds;
  final int? invoicesCalculated;
  final int? activeRoomCount;

  ServiceItem copyWith({
    String? id,
    String? name,
    ServiceBillingType? billingType,
    int? priceVnd,
    String? unit,
    String? description,
    ServiceStatus? status,
    ServiceScopeType? scopeType,
    List<String>? propertyIds,
    List<String>? roomIds,
    int? invoicesCalculated,
    int? activeRoomCount,
  }) {
    return ServiceItem(
      id: id ?? this.id,
      name: name ?? this.name,
      billingType: billingType ?? this.billingType,
      priceVnd: priceVnd ?? this.priceVnd,
      unit: unit ?? this.unit,
      description: description ?? this.description,
      status: status ?? this.status,
      scopeType: scopeType ?? this.scopeType,
      propertyIds: propertyIds ?? this.propertyIds,
      roomIds: roomIds ?? this.roomIds,
      invoicesCalculated: invoicesCalculated ?? this.invoicesCalculated,
      activeRoomCount: activeRoomCount ?? this.activeRoomCount,
    );
  }
}
