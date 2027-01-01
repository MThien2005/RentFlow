enum TenantPaymentStatus { paid, pending, unavailable }

/// Mirrors `Contracts.contract_status`.
enum TenantContractStatus { active, ended }

class TenantContractsOverview {
  const TenantContractsOverview({
    required this.hasLinkedProfile,
    required this.contracts,
  });

  final bool hasLinkedProfile;
  final List<TenantActiveContract> contracts;
}

class TenantActiveContract {
  const TenantActiveContract({
    required this.id,
    required this.code,
    required this.contractStatus,
    required this.representativeTenantId,
    required this.representativeTenantName,
    required this.roomId,
    required this.roomCode,
    required this.propertyName,
    required this.address,
    required this.photoAsset,
    required this.moveInDate,
    required this.endDate,
    required this.moveOutDate,
    required this.monthlyRent,
    required this.depositAmount,
    required this.signedAt,
    required this.createdByName,
    required this.createdAt,
    required this.note,
    required this.paymentStatus,
    this.terminationReason,
    this.terminationNote,
    this.terminatedAt,
    this.depositReceivedAmount,
    this.depositDeductionAmount,
    this.depositDeductionReason,
    this.depositRefundAmount,
    this.depositRefundConfirmed = false,
    this.settlementNote,
  });

  final String id;
  final String code;
  final TenantContractStatus contractStatus;
  final String representativeTenantId;
  final String representativeTenantName;
  final String roomId;
  final String roomCode;
  final String propertyName;
  final String address;
  final String photoAsset;
  final DateTime moveInDate;
  final DateTime endDate;
  final DateTime? moveOutDate;
  final int monthlyRent;
  final int depositAmount;
  final DateTime signedAt;
  final String createdByName;
  final DateTime createdAt;
  final String? note;
  final TenantPaymentStatus paymentStatus;
  final String? terminationReason;
  final String? terminationNote;
  final DateTime? terminatedAt;
  final int? depositReceivedAmount;
  final int? depositDeductionAmount;
  final String? depositDeductionReason;
  final int? depositRefundAmount;
  final bool depositRefundConfirmed;
  final String? settlementNote;
}
