enum TenantPaymentStatus { paid, pending }

/// Mirrors `Contracts.contract_status`.
enum TenantContractStatus { active }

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
}
