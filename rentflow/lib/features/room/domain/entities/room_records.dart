import 'room_utility_billing_config.dart';

enum RoomStatus { occupied, vacant, maintenance }

enum PropertyStatus { active, inactive }

enum InvoiceStatus { paid, unpaid }

enum InvoiceDocumentType { regular, finalSettlement }

enum InvoiceChargeType { rent, electricity, water, service, other }

enum RepairStatus { open, inProgress, completed, rejected, cancelled }

enum TenantLinkState { unknown, pending, linked }

T? _firstWhereOrNull<T>(Iterable<T> values, bool Function(T) test) {
  for (final value in values) {
    if (test(value)) return value;
  }
  return null;
}

class PropertyRecord {
  PropertyRecord({
    required this.id,
    required this.name,
    required this.address,
    required this.ownerId,
    required this.floorCount,
    required this.createdAt,
    required this.status,
    required this.photoAssets,
    this.note,
    this.managerId,
  });

  final String id;
  final String name;
  final String address;
  final String ownerId;
  final String? managerId;
  final int? floorCount;
  final DateTime? createdAt;
  final PropertyStatus status;
  final List<String> photoAssets;
  final String? note;

  PropertyRecord copyWith({
    String? name,
    String? address,
    int? floorCount,
    PropertyStatus? status,
    List<String>? photoAssets,
  }) {
    return PropertyRecord(
      id: id,
      name: name ?? this.name,
      address: address ?? this.address,
      ownerId: ownerId,
      managerId: managerId,
      floorCount: floorCount ?? this.floorCount,
      createdAt: createdAt,
      status: status ?? this.status,
      photoAssets: photoAssets ?? this.photoAssets,
      note: note,
    );
  }
}

class RoomRecord {
  const RoomRecord({
    required this.id,
    required this.code,
    required this.propertyId,
    required this.floor,
    required this.areaSqm,
    required this.rentVnd,
    required this.type,
    required this.status,
    required this.photoAsset,
    this.note = '',
    this.tenantId,
    this.utilityBilling = const RoomUtilityBillingConfig(),
    this.archived = false,
    this.activeContractRentVnd,
  });

  final String id;
  final String code;
  final String propertyId;
  final int? floor;
  final double areaSqm;
  final int rentVnd;
  final String? type;
  final RoomStatus status;
  final String photoAsset;
  final String note;
  final String? tenantId;
  final RoomUtilityBillingConfig utilityBilling;
  final bool archived;

  /// Verified `Contracts.monthly_rent` for the current active tenancy.
  /// `null` means this inventory has not verified an active contract price.
  final int? activeContractRentVnd;

  int? get displayedRentVnd =>
      status == RoomStatus.occupied ? activeContractRentVnd : rentVnd;

  String get displayedRentLabel => status == RoomStatus.occupied
      ? (activeContractRentVnd == null
            ? 'Chưa xác minh giá hợp đồng'
            : 'Giá hợp đồng')
      : 'Giá niêm yết';

  RoomRecord copyWith({
    String? code,
    String? propertyId,
    int? floor,
    double? areaSqm,
    int? rentVnd,
    String? type,
    RoomStatus? status,
    String? note,
    String? tenantId,
    RoomUtilityBillingConfig? utilityBilling,
    int? activeContractRentVnd,
    bool clearTenant = false,
  }) {
    return RoomRecord(
      id: id,
      code: code ?? this.code,
      propertyId: propertyId ?? this.propertyId,
      floor: floor ?? this.floor,
      areaSqm: areaSqm ?? this.areaSqm,
      rentVnd: rentVnd ?? this.rentVnd,
      type: type ?? this.type,
      status: status ?? this.status,
      photoAsset: photoAsset,
      note: note ?? this.note,
      tenantId: clearTenant ? null : tenantId ?? this.tenantId,
      utilityBilling: utilityBilling ?? this.utilityBilling,
      archived: archived,
      activeContractRentVnd:
          activeContractRentVnd ??
          (status != null && status != this.status
              ? null
              : this.activeContractRentVnd),
    );
  }
}

class TenantRecord {
  const TenantRecord({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.roomId,
    this.email,
    this.linkState = TenantLinkState.unknown,
    this.userDocumentId,
  });

  final String id;
  final String fullName;
  final String phone;
  final String roomId;
  final String? email;
  final TenantLinkState linkState;
  final String? userDocumentId;
}

class ContractRecord {
  const ContractRecord({
    required this.id,
    required this.roomId,
    required this.tenantId,
    required this.startDate,
    required this.endDate,
    required this.depositVnd,
    this.monthlyRentVnd,
    this.occupantCount,
  });

  final String id;
  final String roomId;
  final String tenantId;
  final DateTime startDate;
  final DateTime endDate;
  final int depositVnd;
  final int? monthlyRentVnd;
  final int? occupantCount;

  int get daysRemaining => endDate.difference(DateTime.now()).inDays;
}

class InvoiceRecord {
  const InvoiceRecord({
    required this.id,
    required this.roomId,
    required this.contractId,
    required this.amountVnd,
    required this.billingPeriod,
    required this.dueDate,
    required this.status,
    this.paidAt,
    this.charges = const [],
    this.invoiceType = InvoiceDocumentType.regular,
  });

  final String id;
  final String roomId;
  final String contractId;
  final int amountVnd;
  final String billingPeriod;
  final DateTime dueDate;
  final InvoiceStatus status;
  final DateTime? paidAt;
  final List<InvoiceChargeRecord> charges;
  final InvoiceDocumentType invoiceType;

  InvoiceRecord markPaid(DateTime at) => InvoiceRecord(
    id: id,
    roomId: roomId,
    contractId: contractId,
    amountVnd: amountVnd,
    billingPeriod: billingPeriod,
    dueDate: dueDate,
    status: InvoiceStatus.paid,
    paidAt: at,
    charges: charges,
    invoiceType: invoiceType,
  );
}

class InvoiceChargeRecord {
  const InvoiceChargeRecord({
    required this.type,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.amount,
    this.serviceId,
    this.utilityReadingId,
    this.manualChargeKind,
  });

  final InvoiceChargeType type;
  final String description;
  final int quantity;
  final int unitPrice;
  final int amount;
  final String? serviceId;
  final String? utilityReadingId;

  /// SURCHARGE or DISCOUNT for a one-invoice snapshot; null for legacy lines.
  final String? manualChargeKind;
}

class UtilityReadingRecord {
  const UtilityReadingRecord({
    required this.id,
    required this.roomId,
    required this.recordedAt,
    this.electricityKwh,
    this.waterM3,
    this.note = '',
    this.propertyId,
    this.billingPeriod,
    this.periodStart,
    this.electricityPreviousReading,
    this.waterPreviousReading,
    this.electricityReadingId,
    this.waterReadingId,
    this.electricityPreviousReadingId,
    this.waterPreviousReadingId,
    this.recordedBy,
    this.electricityConfirmed = true,
    this.waterConfirmed = true,
  });

  final String id;
  final String roomId;
  final DateTime recordedAt;
  final int? electricityKwh;
  final int? waterM3;
  final String note;
  final String? propertyId;
  final String? billingPeriod;
  final DateTime? periodStart;
  final int? electricityPreviousReading;
  final int? waterPreviousReading;
  final String? electricityReadingId;
  final String? waterReadingId;
  final String? electricityPreviousReadingId;
  final String? waterPreviousReadingId;
  final String? recordedBy;
  final bool electricityConfirmed;
  final bool waterConfirmed;

  DateTime get effectivePeriodStart =>
      periodStart ?? DateTime(recordedAt.year, recordedAt.month);

  int? get electricityConsumption =>
      electricityPreviousReading == null || electricityKwh == null
      ? null
      : electricityKwh! - electricityPreviousReading!;

  int? get waterConsumption => waterPreviousReading == null || waterM3 == null
      ? null
      : waterM3! - waterPreviousReading!;
}

class RepairRequestRecord {
  const RepairRequestRecord({
    required this.id,
    required this.roomId,
    required this.title,
    required this.createdAt,
    required this.status,
    this.issueType = 'other',
    this.description = '',
    this.updatedAt,
  });

  final String id;
  final String roomId;
  final String title;
  final DateTime createdAt;
  final RepairStatus status;

  /// Matches the `issue_type` values of `MaintenanceRequests`.
  final String issueType;
  final String description;
  final DateTime? updatedAt;

  RepairRequestRecord withStatus(RepairStatus next, DateTime at) =>
      RepairRequestRecord(
        id: id,
        roomId: roomId,
        title: title,
        createdAt: createdAt,
        status: next,
        issueType: issueType,
        description: description,
        updatedAt: at,
      );
}

class RoomInventory {
  const RoomInventory({
    required this.properties,
    required this.rooms,
    required this.tenants,
    required this.contracts,
    required this.invoices,
    required this.utilityReadings,
    required this.repairRequests,
    this.businessDataAvailable = true,
  });

  final List<PropertyRecord> properties;
  final List<RoomRecord> rooms;
  final List<TenantRecord> tenants;
  final List<ContractRecord> contracts;
  final List<InvoiceRecord> invoices;
  final List<UtilityReadingRecord> utilityReadings;
  final List<RepairRequestRecord> repairRequests;
  final bool businessDataAvailable;

  RoomStatistics statisticsFor(Iterable<RoomRecord> selectedRooms) {
    final rooms = selectedRooms.where((room) => !room.archived).toList();
    final roomIds = rooms.map((room) => room.id).toSet();
    return RoomStatistics(
      totalRooms: rooms.length,
      occupiedRooms: rooms
          .where((room) => room.status == RoomStatus.occupied)
          .length,
      vacantRooms: rooms
          .where((room) => room.status == RoomStatus.vacant)
          .length,
      expiringContractCount: contracts
          .where(
            (contract) =>
                roomIds.contains(contract.roomId) &&
                contract.daysRemaining >= 0 &&
                contract.daysRemaining <= 45,
          )
          .length,
      openRepairCount: repairRequests
          .where(
            (request) =>
                roomIds.contains(request.roomId) &&
                request.status != RepairStatus.completed &&
                request.status != RepairStatus.rejected,
          )
          .length,
    );
  }

  int get occupiedRoomCount => statisticsFor(rooms).occupiedRooms;
  int get vacantRoomCount => statisticsFor(rooms).vacantRooms;
  int get expiringContractCount => statisticsFor(rooms).expiringContractCount;
  int get openRepairCount => statisticsFor(rooms).openRepairCount;

  RoomDetail? detailFor(String roomId) {
    final room = _firstWhereOrNull(rooms, (item) => item.id == roomId);
    if (room == null) return null;
    final property = _firstWhereOrNull(
      properties,
      (item) => item.id == room.propertyId,
    );
    if (property == null) return null;
    final tenant = _firstWhereOrNull(
      tenants,
      (item) => item.id == room.tenantId,
    );
    final contract = _firstWhereOrNull(
      contracts,
      (item) => item.roomId == room.id,
    );
    return RoomDetail(
      room: room,
      property: property,
      tenant: tenant,
      contract: contract,
      invoices: invoices.where((item) => item.roomId == room.id).toList(),
      utilityReadings: utilityReadings
          .where((item) => item.roomId == room.id)
          .toList(),
      repairRequests: repairRequests
          .where((item) => item.roomId == room.id)
          .toList(),
      businessDataAvailable: businessDataAvailable,
      utilityReadingsAvailable: businessDataAvailable,
    );
  }
}

class RoomStatistics {
  const RoomStatistics({
    required this.totalRooms,
    required this.occupiedRooms,
    required this.vacantRooms,
    required this.expiringContractCount,
    required this.openRepairCount,
  });

  final int totalRooms;
  final int occupiedRooms;
  final int vacantRooms;
  final int expiringContractCount;
  final int openRepairCount;
}

class RoomDetail {
  const RoomDetail({
    required this.room,
    required this.property,
    required this.tenant,
    required this.contract,
    required this.invoices,
    required this.utilityReadings,
    required this.repairRequests,
    this.businessDataAvailable = true,
    this.utilityReadingsAvailable = false,
    this.tenancyDataAvailable = false,
    this.tenancyInconsistent = false,
  });

  final RoomRecord room;
  final PropertyRecord property;
  final TenantRecord? tenant;
  final ContractRecord? contract;
  final List<InvoiceRecord> invoices;
  final List<UtilityReadingRecord> utilityReadings;
  final List<RepairRequestRecord> repairRequests;
  final bool businessDataAvailable;
  final bool utilityReadingsAvailable;
  final bool tenancyDataAvailable;
  final bool tenancyInconsistent;

  bool get canCreateTenancy =>
      !room.archived &&
      room.status == RoomStatus.vacant &&
      !tenancyInconsistent &&
      contract == null;

  String? get invoiceEligibilityReason {
    if (property.status != PropertyStatus.active) {
      return 'Nhà trọ đã được lưu trữ hoặc ngừng hoạt động.';
    }
    if (room.archived) return 'Phòng đã được lưu trữ.';
    if (room.status == RoomStatus.vacant) {
      return 'Phòng chưa có hợp đồng thuê hợp lệ.';
    }
    if (room.status == RoomStatus.maintenance) {
      return 'Phòng đang bảo trì; không thể tạo hóa đơn định kỳ.';
    }
    if (tenancyInconsistent) {
      return 'Thông tin phòng và hợp đồng chưa khớp; cần kiểm tra trước khi lập hóa đơn.';
    }
    if (!businessDataAvailable && !tenancyDataAvailable) {
      return 'Chưa tải được dữ liệu hợp đồng của phòng.';
    }
    final currentContract = contract;
    if (currentContract == null) return 'Phòng chưa có hợp đồng hợp lệ.';
    if (currentContract.tenantId.trim().isEmpty) {
      return 'Hợp đồng chưa gắn hồ sơ người thuê; không thể tạo hóa đơn.';
    }
    final currentTenant = tenant;
    if (currentTenant == null) {
      return 'Phòng chưa có hồ sơ người thuê; không thể tạo hóa đơn.';
    }
    if (currentTenant.id != currentContract.tenantId ||
        currentTenant.roomId != room.id ||
        (room.tenantId != null && room.tenantId != currentContract.tenantId)) {
      return 'Hồ sơ người thuê không khớp hợp đồng của phòng; cần kiểm tra trước khi tạo hóa đơn.';
    }
    if (currentContract.monthlyRentVnd == null ||
        currentContract.monthlyRentVnd! < 0) {
      return 'Hợp đồng thiếu đơn giá thuê hợp lệ.';
    }
    final now = DateTime.now();
    final periodStart = DateTime(now.year, now.month);
    final periodEnd = DateTime(now.year, now.month + 1, 0);
    if (currentContract.endDate.isBefore(periodStart) ||
        currentContract.startDate.isAfter(periodEnd)) {
      return 'Hợp đồng không có ngày hiệu lực trong kỳ hiện tại.';
    }
    final periodLabel = '${now.month.toString().padLeft(2, '0')}/${now.year}';
    if (invoices.any(
      (invoice) =>
          invoice.billingPeriod == periodLabel &&
          invoice.contractId == currentContract.id,
    )) {
      return 'Hợp đồng này đã có hóa đơn trong kỳ hiện tại.';
    }
    return null;
  }

  bool get canCreateInvoice => invoiceEligibilityReason == null;

  RoomDetail withTenancy({
    TenantRecord? tenant,
    ContractRecord? contract,
    bool inconsistent = false,
  }) => RoomDetail(
    room: room,
    property: property,
    tenant: tenant,
    contract: contract,
    invoices: invoices,
    utilityReadings: utilityReadings,
    repairRequests: repairRequests,
    businessDataAvailable: businessDataAvailable,
    utilityReadingsAvailable: utilityReadingsAvailable,
    tenancyDataAvailable: true,
    tenancyInconsistent: inconsistent,
  );

  RoomDetail withUtilityReadings(List<UtilityReadingRecord> readings) =>
      RoomDetail(
        room: room,
        property: property,
        tenant: tenant,
        contract: contract,
        invoices: invoices,
        utilityReadings: List.unmodifiable(readings),
        repairRequests: repairRequests,
        businessDataAvailable: businessDataAvailable,
        utilityReadingsAvailable: true,
        tenancyDataAvailable: tenancyDataAvailable,
        tenancyInconsistent: tenancyInconsistent,
      );
}
