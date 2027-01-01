import '../../../room/domain/entities/room_records.dart';
import '../../../room/domain/entities/room_utility_billing_config.dart';
import '../../../utility/domain/entities/utility_rate.dart';
import '../../../service/domain/entities/service_records.dart';

enum RentCalculationMethod { fullMonth, actualDays }

extension RentCalculationMethodLabel on RentCalculationMethod {
  String get label => switch (this) {
    RentCalculationMethod.fullMonth => 'Tính trọn tháng',
    RentCalculationMethod.actualDays => 'Theo ngày thuê thực tế',
  };

  String get firestoreValue => switch (this) {
    RentCalculationMethod.fullMonth => 'FULL_MONTH',
    RentCalculationMethod.actualDays => 'ACTUAL_DAYS',
  };
}

enum InvoiceElectricityBillingMode { byKwh, byPerson, fixedPerRoom }

enum InvoiceWaterBillingMode { byM3, byPerson, fixedPerRoom }

enum InvoiceManualChargeKind { surcharge, discount }

class InvoiceManualCharge {
  const InvoiceManualCharge({
    required this.id,
    required this.kind,
    required this.name,
    required this.amountVnd,
  });

  final String id;
  final InvoiceManualChargeKind kind;
  final String name;

  /// Always positive. Discount semantics are carried by [kind].
  final int amountVnd;
}

extension InvoiceElectricityBillingModeLabel on InvoiceElectricityBillingMode {
  String get label => switch (this) {
    InvoiceElectricityBillingMode.byKwh => 'Theo kWh',
    InvoiceElectricityBillingMode.byPerson => 'Theo đầu người',
    InvoiceElectricityBillingMode.fixedPerRoom => 'Cố định theo phòng',
  };
  String get firestoreValue => switch (this) {
    InvoiceElectricityBillingMode.byKwh => 'BY_KWH',
    InvoiceElectricityBillingMode.byPerson => 'BY_PERSON',
    InvoiceElectricityBillingMode.fixedPerRoom => 'FIXED_PER_ROOM',
  };
}

extension InvoiceWaterBillingModeLabel on InvoiceWaterBillingMode {
  String get label => switch (this) {
    InvoiceWaterBillingMode.byM3 => 'Theo m³',
    InvoiceWaterBillingMode.byPerson => 'Theo đầu người',
    InvoiceWaterBillingMode.fixedPerRoom => 'Cố định theo phòng',
  };
  String get firestoreValue => switch (this) {
    InvoiceWaterBillingMode.byM3 => 'BY_M3',
    InvoiceWaterBillingMode.byPerson => 'BY_PERSON',
    InvoiceWaterBillingMode.fixedPerRoom => 'FIXED_PER_ROOM',
  };
}

class InvoiceCreationCatalog {
  const InvoiceCreationCatalog({
    required this.rooms,
    required this.services,
    this.rentVndByRoomId = const {},
    this.rentDaysByRoomId = const {},
    this.servicePricesByRoomId = const {},
    this.utilityChargesByRoomId = const {},
    this.utilityRatesByRoomId = const {},
    this.utilityBillingByRoomId = const {},
    this.utilityPreviousReadingsByRoomId = const {},
    this.utilityServicePricesByRoomId = const {},
    this.roomsWithCurrentUtilityReading = const {},
    this.roomsWithIssuedInvoices = const {},
    this.utilityTypesWithCurrentReadingsByRoomId = const {},
    this.warnings = const [],
  });

  final List<RoomDetail> rooms;
  final List<ServiceItem> services;

  /// Rent charges for this billing period, keyed by Room document ID.
  final Map<String, int> rentVndByRoomId;

  /// Number of contract days billed for rent, keyed by Room document ID.
  final Map<String, int> rentDaysByRoomId;

  /// Prices from active Services documents eligible for each room.
  final Map<String, Map<String, InvoiceServicePrice>> servicePricesByRoomId;

  /// Confirmed, period-specific utility meter charges keyed by room ID.
  final Map<String, List<InvoiceUtilityCharge>> utilityChargesByRoomId;

  /// Period rates available for recording a meter reading from the invoice flow.
  final Map<String, Map<InvoiceChargeType, InvoiceUtilityRate>>
  utilityRatesByRoomId;

  final Map<String, RoomUtilityBillingConfig> utilityBillingByRoomId;
  final Map<String, Map<InvoiceChargeType, int>>
  utilityPreviousReadingsByRoomId;
  final Map<String, Map<InvoiceChargeType, InvoiceUtilityServicePrice>>
  utilityServicePricesByRoomId;

  /// Rooms that already have any immutable meter record for the selected period.
  final Set<String> roomsWithCurrentUtilityReading;

  /// Rooms whose immutable invoice already exists for the selected period.
  final Set<String> roomsWithIssuedInvoices;
  final Map<String, Set<InvoiceChargeType>>
  utilityTypesWithCurrentReadingsByRoomId;
  final List<String> warnings;

  InvoiceCreationCatalog withUtilityRate({
    required String propertyId,
    required InvoiceUtilityRate rate,
  }) {
    final type = rate.type;
    final updatedRates = <String, Map<InvoiceChargeType, InvoiceUtilityRate>>{
      for (final entry in utilityRatesByRoomId.entries)
        entry.key: Map<InvoiceChargeType, InvoiceUtilityRate>.from(entry.value),
    };
    final updatedCharges = <String, List<InvoiceUtilityCharge>>{
      for (final entry in utilityChargesByRoomId.entries)
        entry.key: List<InvoiceUtilityCharge>.from(entry.value),
    };
    for (final room in rooms.where((room) => room.property.id == propertyId)) {
      final rates = updatedRates.putIfAbsent(
        room.room.id,
        () => <InvoiceChargeType, InvoiceUtilityRate>{},
      );
      rates[type] = rate;
      final charges = updatedCharges[room.room.id];
      if (charges == null) continue;
      updatedCharges[room.room.id] = [
        for (final charge in charges)
          if (charge.type == type)
            InvoiceUtilityCharge(
              type: charge.type,
              readingId: charge.readingId,
              rateId: rate.id,
              previousReading: charge.previousReading,
              currentReading: charge.currentReading,
              unit: charge.unit,
              unitPrice: rate.unitPrice,
              quantity: charge.quantity,
              amount: charge.quantity * rate.unitPrice,
            )
          else
            charge,
      ];
    }
    return InvoiceCreationCatalog(
      rooms: rooms,
      services: services,
      rentVndByRoomId: rentVndByRoomId,
      rentDaysByRoomId: rentDaysByRoomId,
      servicePricesByRoomId: servicePricesByRoomId,
      utilityChargesByRoomId: updatedCharges,
      utilityRatesByRoomId: updatedRates,
      utilityBillingByRoomId: utilityBillingByRoomId,
      utilityPreviousReadingsByRoomId: utilityPreviousReadingsByRoomId,
      utilityServicePricesByRoomId: utilityServicePricesByRoomId,
      roomsWithCurrentUtilityReading: roomsWithCurrentUtilityReading,
      roomsWithIssuedInvoices: roomsWithIssuedInvoices,
      utilityTypesWithCurrentReadingsByRoomId:
          utilityTypesWithCurrentReadingsByRoomId,
      warnings: warnings,
    );
  }

  InvoiceCreationCatalog withoutUtilityRate({
    required String propertyId,
    required InvoiceChargeType type,
  }) {
    final updatedRates = <String, Map<InvoiceChargeType, InvoiceUtilityRate>>{
      for (final entry in utilityRatesByRoomId.entries)
        entry.key: Map<InvoiceChargeType, InvoiceUtilityRate>.from(entry.value)
          ..remove(type),
    };
    final updatedCharges = <String, List<InvoiceUtilityCharge>>{
      for (final entry in utilityChargesByRoomId.entries)
        entry.key: List<InvoiceUtilityCharge>.from(entry.value),
    };
    for (final room in rooms.where((room) => room.property.id == propertyId)) {
      final charges = updatedCharges[room.room.id];
      if (charges != null) {
        updatedCharges[room.room.id] = charges
            .where((charge) => charge.type != type)
            .toList(growable: false);
      }
    }
    return InvoiceCreationCatalog(
      rooms: rooms,
      services: services,
      rentVndByRoomId: rentVndByRoomId,
      rentDaysByRoomId: rentDaysByRoomId,
      servicePricesByRoomId: servicePricesByRoomId,
      utilityChargesByRoomId: updatedCharges,
      utilityRatesByRoomId: updatedRates,
      utilityBillingByRoomId: utilityBillingByRoomId,
      utilityPreviousReadingsByRoomId: utilityPreviousReadingsByRoomId,
      utilityServicePricesByRoomId: utilityServicePricesByRoomId,
      roomsWithCurrentUtilityReading: roomsWithCurrentUtilityReading,
      roomsWithIssuedInvoices: roomsWithIssuedInvoices,
      utilityTypesWithCurrentReadingsByRoomId:
          utilityTypesWithCurrentReadingsByRoomId,
      warnings: warnings,
    );
  }
}

class InvoiceServicePrice {
  const InvoiceServicePrice({this.appliedServiceId, required this.unitPrice});

  final String? appliedServiceId;
  final int unitPrice;
}

class InvoiceUtilityCharge {
  const InvoiceUtilityCharge({
    required this.type,
    required this.readingId,
    required this.rateId,
    required this.previousReading,
    required this.currentReading,
    required this.unit,
    required this.unitPrice,
    required this.quantity,
    required this.amount,
  });

  final InvoiceChargeType type;
  final String readingId;
  final String rateId;
  final int previousReading;
  final int currentReading;
  final String unit;
  final int unitPrice;
  final int quantity;
  final int amount;
}

class InvoiceUtilityRate {
  const InvoiceUtilityRate({
    required this.id,
    required this.type,
    required this.utilityType,
    required this.unit,
    required this.unitPrice,
  });

  final String id;
  final InvoiceChargeType type;
  final UtilityType utilityType;
  final String unit;
  final int unitPrice;
}

class InvoiceUtilityServicePrice {
  const InvoiceUtilityServicePrice({
    required this.serviceId,
    required this.unitPrice,
    required this.unit,
    this.appliedServiceId,
  });

  final String serviceId;
  final int unitPrice;
  final String unit;
  final String? appliedServiceId;
}

class InvoiceCreationRequest {
  const InvoiceCreationRequest({
    required this.roomId,
    required this.billingPeriod,
    required this.dueDate,
    required this.serviceQuantities,
    this.electricityMode = InvoiceElectricityBillingMode.byKwh,
    this.waterMode = InvoiceWaterBillingMode.byM3,
    this.electricityPersonCount,
    this.waterPersonCount,
    this.electricityUnitPrice,
    this.waterUnitPrice,
    this.rentCalculationMethod = RentCalculationMethod.actualDays,
    this.propertyId,
    this.manualCharges = const [],
    this.finalSettlementContractId,
    this.finalSettlementTenantId,
    this.finalSettlementMoveOutDate,
    this.finalSettlementSourceInvoiceId,
    this.finalSettlementNoDuplicateConfirmed = false,
  });

  final String roomId;
  final String billingPeriod;
  final DateTime dueDate;
  final Map<String, int> serviceQuantities;
  final InvoiceElectricityBillingMode electricityMode;
  final InvoiceWaterBillingMode waterMode;
  final int? electricityPersonCount;
  final int? waterPersonCount;

  /// Per-invoice snapshot price for electricity methods that are not metered.
  final int? electricityUnitPrice;

  /// Per-invoice snapshot price for water methods that are not metered.
  final int? waterUnitPrice;
  final RentCalculationMethod rentCalculationMethod;
  final String? propertyId;
  final List<InvoiceManualCharge> manualCharges;
  final String? finalSettlementContractId;
  final String? finalSettlementTenantId;
  final DateTime? finalSettlementMoveOutDate;
  final String? finalSettlementSourceInvoiceId;
  final bool finalSettlementNoDuplicateConfirmed;
}

class InvoiceCreationRouteArguments {
  const InvoiceCreationRouteArguments({
    required this.propertyId,
    this.roomId,
    this.contractId,
    this.tenantId,
    this.finalSettlementMoveOutDate,
    this.finalSettlementSourceInvoiceId,
    this.finalSettlementSourceInvoiceTotal,
    this.finalSettlementSourceInvoicePaid,
    this.finalSettlementSourceInvoiceRemaining,
  });

  final String propertyId;
  final String? roomId;
  final String? contractId;
  final String? tenantId;
  final DateTime? finalSettlementMoveOutDate;
  final String? finalSettlementSourceInvoiceId;
  final int? finalSettlementSourceInvoiceTotal;
  final int? finalSettlementSourceInvoicePaid;
  final int? finalSettlementSourceInvoiceRemaining;
}
