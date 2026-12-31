enum OwnerContractState { active, expiring, expired }

/// A `Contracts` document joined with its tenant, room and property.
class OwnerContract {
  const OwnerContract({
    required this.contractId,
    required this.contractEnded,
    this.archived = false,
    required this.createdAt,
    required this.createdByName,
    required this.depositAmount,
    required this.endDate,
    required this.monthlyRent,
    required this.moveInDate,
    required this.startDate,
    required this.representativeTenantId,
    required this.tenantName,
    this.tenantPhone = '',
    required this.roomId,
    required this.roomCode,
    required this.propertyId,
    required this.propertyName,
    required this.address,
    required this.photoAsset,
    required this.signedAt,
    this.moveOutDate,
    this.note,
    this.terminationReason,
    this.terminationNote,
    this.terminatedAt,
    this.terminatedBy,
    this.depositReceivedAmount,
    this.depositDeductionAmount,
    this.depositDeductionReason,
    this.depositRefundAmount,
    this.depositRefundConfirmed = false,
    this.settlementNote,
    this.finalInvoiceDecision,
    this.finalInvoiceId,
  });

  static const expiringWithinDays = 45;

  final String contractId;
  final bool contractEnded;
  final bool archived;
  final DateTime createdAt;
  final String createdByName;
  final int depositAmount;
  final DateTime endDate;
  final int monthlyRent;
  final DateTime moveInDate;
  final DateTime startDate;
  final DateTime? moveOutDate;
  final String? note;
  final String? terminationReason;
  final String? terminationNote;
  final DateTime? terminatedAt;
  final String? terminatedBy;
  final int? depositReceivedAmount;
  final int? depositDeductionAmount;
  final String? depositDeductionReason;
  final int? depositRefundAmount;
  final bool depositRefundConfirmed;
  final String? settlementNote;
  final String? finalInvoiceDecision;
  final String? finalInvoiceId;
  final String representativeTenantId;
  final String tenantName;
  final String tenantPhone;
  final String roomId;
  final String roomCode;
  final String propertyId;
  final String propertyName;
  final String address;
  final String photoAsset;
  final DateTime signedAt;

  OwnerContractState stateAt(DateTime now) {
    if (contractEnded || endDate.isBefore(now)) {
      return OwnerContractState.expired;
    }
    return endDate.difference(now).inDays <= expiringWithinDays
        ? OwnerContractState.expiring
        : OwnerContractState.active;
  }
}

class ContractTerminationDraft {
  const ContractTerminationDraft({
    required this.contractId,
    required this.actualEndDate,
    required this.reason,
    required this.note,
    required this.depositReceivedAmount,
    required this.depositDeductionAmount,
    required this.depositDeductionReason,
    required this.depositRefundConfirmed,
    required this.settlementNote,
    required this.finalInvoiceDecision,
    this.finalInvoiceId,
  });

  final String contractId;
  final DateTime actualEndDate;
  final String reason;
  final String note;
  final int depositReceivedAmount;
  final int depositDeductionAmount;
  final String depositDeductionReason;
  final bool depositRefundConfirmed;
  final String settlementNote;
  final String finalInvoiceDecision;
  final String? finalInvoiceId;

  int get refundAmount => depositReceivedAmount - depositDeductionAmount;
}

class ContractTermsDraft {
  const ContractTermsDraft({
    required this.contractId,
    required this.endDate,
    required this.monthlyRent,
    required this.note,
    required this.expectedEndDate,
    required this.expectedMonthlyRent,
    required this.expectedNote,
  });

  final String contractId;
  final DateTime endDate;
  final int monthlyRent;
  final String note;
  final DateTime expectedEndDate;
  final int expectedMonthlyRent;
  final String expectedNote;
}

class OwnerContractDirectory {
  const OwnerContractDirectory({
    required this.contracts,
    required this.properties,
  });

  final List<OwnerContract> contracts;
  final List<({String id, String name})> properties;
}

class ContractTenant {
  const ContractTenant({
    required this.id,
    required this.name,
    required this.phone,
  });

  final String id;
  final String name;
  final String phone;
}

class ContractDraft {
  const ContractDraft({
    required this.propertyId,
    required this.roomId,
    required this.tenantName,
    required this.tenantPhone,
    required this.endDate,
    required this.monthlyRent,
    required this.depositAmount,
    required this.note,
    this.reuseTenantId,
  });

  final String propertyId;
  final String roomId;
  final String tenantName;
  final String tenantPhone;
  final DateTime endDate;
  final int monthlyRent;
  final int depositAmount;
  final String note;
  final String? reuseTenantId;
}
