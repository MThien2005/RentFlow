import '../../../room/domain/entities/room_records.dart';

class PropertySummary {
  const PropertySummary({
    required this.property,
    required this.totalRooms,
    required this.occupiedRooms,
    required this.vacantRooms,
  });

  final PropertyRecord property;
  final int totalRooms;
  final int occupiedRooms;
  final int vacantRooms;

  double get occupancyRate => totalRooms == 0 ? 0 : occupiedRooms / totalRooms;
}

class PropertyPortfolio {
  const PropertyPortfolio(this.inventory);

  final RoomInventory inventory;

  List<PropertySummary> get summaries => [
    for (final property in inventory.properties) summaryFor(property),
  ];

  int get activePropertyCount => inventory.properties
      .where((property) => property.status == PropertyStatus.active)
      .length;

  int get inactivePropertyCount => inventory.properties
      .where((property) => property.status == PropertyStatus.inactive)
      .length;

  PropertySummary summaryFor(PropertyRecord property) {
    final rooms = inventory.rooms
        .where((room) => room.propertyId == property.id && !room.archived)
        .toList();
    return PropertySummary(
      property: property,
      totalRooms: rooms.length,
      occupiedRooms: rooms
          .where((room) => room.status == RoomStatus.occupied)
          .length,
      vacantRooms: rooms
          .where((room) => room.status == RoomStatus.vacant)
          .length,
    );
  }

  PropertyDetail? detailFor(String propertyId) {
    final properties = inventory.properties.where(
      (property) => property.id == propertyId,
    );
    if (properties.isEmpty) return null;
    final property = properties.first;
    final rooms = inventory.rooms
        .where((room) => room.propertyId == propertyId)
        .toList();
    final roomIds = rooms.map((room) => room.id).toSet();
    return PropertyDetail(
      summary: summaryFor(property),
      rooms: rooms,
      tenants: inventory.tenants
          .where((tenant) => roomIds.contains(tenant.roomId))
          .toList(),
      contracts: inventory.contracts
          .where((contract) => roomIds.contains(contract.roomId))
          .toList(),
      invoices: inventory.invoices
          .where((invoice) => roomIds.contains(invoice.roomId))
          .toList(),
      utilityReadings: inventory.utilityReadings
          .where((reading) => roomIds.contains(reading.roomId))
          .toList(),
      repairRequests: inventory.repairRequests
          .where((request) => roomIds.contains(request.roomId))
          .toList(),
      businessDataAvailable: inventory.businessDataAvailable,
    );
  }
}

class PropertyDetail {
  const PropertyDetail({
    required this.summary,
    required this.rooms,
    required this.tenants,
    required this.contracts,
    required this.invoices,
    required this.utilityReadings,
    required this.repairRequests,
    this.businessDataAvailable = true,
  });

  final PropertySummary summary;
  final List<RoomRecord> rooms;
  final List<TenantRecord> tenants;
  final List<ContractRecord> contracts;
  final List<InvoiceRecord> invoices;
  final List<UtilityReadingRecord> utilityReadings;
  final List<RepairRequestRecord> repairRequests;
  final bool businessDataAvailable;

  List<PropertyContractEntry> get contractEntries {
    final roomsById = {for (final room in rooms) room.id: room};
    final tenantsById = {for (final tenant in tenants) tenant.id: tenant};
    return [
      for (final contract in contracts)
        if (roomsById[contract.roomId] case final room?)
          PropertyContractEntry(
            contract: contract,
            room: room,
            tenant: tenantsById[contract.tenantId],
          ),
    ];
  }

  List<PropertyInvoiceEntry> get currentMonthInvoiceEntries {
    final period = _periodFor(DateTime.now());
    final roomsById = {for (final room in rooms) room.id: room};
    final matchingInvoices =
        invoices.where((invoice) => invoice.billingPeriod == period).toList()
          ..sort((first, second) => first.roomId.compareTo(second.roomId));
    return [
      for (final invoice in matchingInvoices)
        if (roomsById[invoice.roomId] case final room?)
          PropertyInvoiceEntry(invoice: invoice, room: room),
    ];
  }

  int revenueFor(DateTime month) {
    final period = _periodFor(month);
    return invoices
        .where((invoice) => invoice.billingPeriod == period)
        .fold(0, (total, invoice) => total + invoice.amountVnd);
  }

  int get currentMonthRevenueVnd => revenueFor(DateTime.now());

  int get previousMonthRevenueVnd =>
      revenueFor(DateTime(DateTime.now().year, DateTime.now().month - 1));

  double? get revenueGrowthPercent {
    final previous = previousMonthRevenueVnd;
    if (previous == 0) return null;
    return (currentMonthRevenueVnd - previous) / previous * 100;
  }

  static String _periodFor(DateTime date) =>
      '${date.month.toString().padLeft(2, '0')}/${date.year}';
}

class PropertyContractEntry {
  const PropertyContractEntry({
    required this.contract,
    required this.room,
    required this.tenant,
  });

  final ContractRecord contract;
  final RoomRecord room;
  final TenantRecord? tenant;
}

class PropertyInvoiceEntry {
  const PropertyInvoiceEntry({required this.invoice, required this.room});

  final InvoiceRecord invoice;
  final RoomRecord room;
}
