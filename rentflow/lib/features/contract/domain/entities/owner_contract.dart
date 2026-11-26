enum OwnerContractState { active, expiring, expired }

/// A `Contracts` document joined with its tenant, room and property.
class OwnerContract {
  const OwnerContract({
    required this.contractId,
    required this.contractEnded,
    required this.createdAt,
    required this.createdByName,
    required this.depositAmount,
    required this.endDate,
    required this.monthlyRent,
    required this.moveInDate,
    required this.representativeTenantId,
    required this.tenantName,
    required this.roomId,
    required this.roomCode,
    required this.propertyId,
    required this.propertyName,
    required this.address,
    required this.photoAsset,
    required this.signedAt,
    this.moveOutDate,
    this.note,
  });

  static const expiringWithinDays = 45;

  final String contractId;
  final bool contractEnded;
  final DateTime createdAt;
  final String createdByName;
  final int depositAmount;
  final DateTime endDate;
  final int monthlyRent;
  final DateTime moveInDate;
  final DateTime? moveOutDate;
  final String? note;
  final String representativeTenantId;
  final String tenantName;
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

class OwnerContractDirectory {
  const OwnerContractDirectory({
    required this.contracts,
    required this.properties,
  });

  final List<OwnerContract> contracts;
  final List<({String id, String name})> properties;
}
