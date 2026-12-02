enum RoomStatus { occupied, vacant, maintenance }

enum PropertyStatus { active, inactive }

enum InvoiceStatus { paid, unpaid }

enum InvoiceChargeType { rent, electricity, water, service, other }

enum RepairStatus { open, inProgress, completed, rejected }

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
    );
  }
}

class TenantRecord {
  const TenantRecord({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.roomId,
  });

  final String id;
  final String fullName;
  final String phone;
  final String roomId;
}

class ContractRecord {
  const ContractRecord({
    required this.id,
    required this.roomId,
    required this.tenantId,
    required this.startDate,
    required this.endDate,
    required this.depositVnd,
  });

  final String id;
  final String roomId;
  final String tenantId;
  final DateTime startDate;
  final DateTime endDate;
  final int depositVnd;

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
  });

  final InvoiceChargeType type;
  final String description;
  final int quantity;
  final int unitPrice;
  final int amount;
  final String? serviceId;
  final String? utilityReadingId;
}

class UtilityReadingRecord {
  const UtilityReadingRecord({
    required this.id,
    required this.roomId,
    required this.recordedAt,
    required this.electricityKwh,
    required this.waterM3,
    required this.note,
  });

  final String id;
  final String roomId;
  final DateTime recordedAt;
  final int electricityKwh;
  final int waterM3;
  final String note;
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
    final rooms = selectedRooms.toList();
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
  });

  final RoomRecord room;
  final PropertyRecord property;
  final TenantRecord? tenant;
  final ContractRecord? contract;
  final List<InvoiceRecord> invoices;
  final List<UtilityReadingRecord> utilityReadings;
  final List<RepairRequestRecord> repairRequests;
}
