class TenantProperty {
  const TenantProperty({required this.id, this.name, this.address});

  final String id;
  final String? name;
  final String? address;
}

class TenantRoom {
  const TenantRoom({
    required this.id,
    required this.propertyId,
    this.number,
    this.photoAsset,
  });

  final String id;
  final String propertyId;
  final String? number;
  final String? photoAsset;
}

class TenantContract {
  const TenantContract({
    required this.id,
    required this.code,
    required this.tenantId,
    required this.roomId,
    required this.startDate,
    required this.endDate,
  });

  final String id;
  final String code;
  final String tenantId;
  final String roomId;
  final DateTime startDate;
  final DateTime endDate;
}

class TenantInvoice {
  const TenantInvoice({
    required this.id,
    required this.contractId,
    required this.amount,
    required this.period,
    required this.dueDate,
  });

  final String id;
  final String contractId;
  final int amount;
  final DateTime period;
  final DateTime dueDate;
}

class TenantDashboard {
  const TenantDashboard({
    required this.property,
    required this.room,
    required this.contract,
    required this.invoice,
    required this.unreadNotifications,
    this.isDemoData = false,
  });

  final TenantProperty property;
  final TenantRoom room;
  final TenantContract contract;
  final TenantInvoice? invoice;
  final int unreadNotifications;
  final bool isDemoData;
}
