class ContractDocumentRepository {
  constructor(db) {
    this.db = db;
  }

  async getOwnerContractContext(contractId, ownerId) {
    if (!safeDocumentId(contractId) || !safeDocumentId(ownerId)) {
      throw notFound();
    }

    return this.db.runTransaction(async (transaction) => {
      const contractRef = this.db.collection("Contracts").doc(contractId);
      const contractSnapshot = await transaction.get(contractRef);
      if (!contractSnapshot.exists) throw notFound();
      const contract = contractSnapshot.data();
      if (contract.owner_id !== ownerId) throw notFound();

      const { property_id: propertyId, room_id: roomId, tenant_id: tenantId } = contract;
      if (![propertyId, roomId, tenantId].every(safeDocumentId)) {
        throw invalidContract();
      }
      const [propertySnapshot, roomSnapshot, tenantSnapshot] = await Promise.all([
        transaction.get(this.db.collection("Properties").doc(propertyId)),
        transaction.get(this.db.collection("Rooms").doc(roomId)),
        transaction.get(this.db.collection("Tenants").doc(tenantId)),
      ]);
      if (!propertySnapshot.exists || !roomSnapshot.exists || !tenantSnapshot.exists) {
        throw invalidContract();
      }

      const property = propertySnapshot.data();
      const room = roomSnapshot.data();
      const tenant = tenantSnapshot.data();
      if (property.owner_id !== ownerId ||
          room.property_id !== propertyId ||
          tenant.owner_id !== ownerId || tenant.tenant_id !== tenantId) {
        throw invalidContract();
      }

      return { contract, property, room, tenant };
    });
  }
}

function safeDocumentId(value) {
  return typeof value === "string" && value.trim().length > 0 && !value.includes("/");
}

function notFound() {
  return documentError(404, "CONTRACT_NOT_FOUND", "Không tìm thấy hợp đồng trong phạm vi tài khoản Owner.");
}

function invalidContract() {
  return documentError(409, "CONTRACT_LINK_INVALID", "Không thể xác minh đầy đủ liên kết hợp đồng, người thuê, phòng và nhà.");
}

function documentError(status, code, message) {
  return Object.assign(new Error(message), { status, code });
}

module.exports = { ContractDocumentRepository };
