const ACTIVE = "ACTIVE";

/** Reads the existing RentFlow identity collections. This repository only
 * returns records from Firebase Admin; request fields are never used as IDs. */
class UserRepository {
  constructor(db) {
    this.db = db;
  }

  async findIdentityByFirebaseUid(firebaseUid) {
    const mappingSnapshot = await this.db
      .collection("AuthUidMappings")
      .doc(firebaseUid)
      .get();

    if (!mappingSnapshot.exists) return null;

    const mapping = mappingSnapshot.data();
    const userDocumentId = mapping.user_document_id;
    const userId = mapping.user_id;
    if (
      typeof userDocumentId !== "string" ||
      !userDocumentId ||
      userDocumentId.includes("/") ||
      typeof userId !== "string" ||
      !userId
    ) {
      return null;
    }

    const userSnapshot = await this.db
      .collection("Users")
      .doc(userDocumentId)
      .get();
    if (!userSnapshot.exists) return null;

    const user = userSnapshot.data();
    if (
      user.firebase_uid !== firebaseUid ||
      user.user_id !== userId ||
      typeof user.role !== "string" ||
      typeof user.account_status !== "string"
    ) {
      return null;
    }

    return {
      firebaseUid,
      userDocumentId,
      userId,
      fullName: typeof user.full_name === "string" ? user.full_name : "",
      role: user.role,
      accountStatus: user.account_status,
    };
  }

  async findManagerAssignment(firebaseUid) {
    const snapshot = await this.db
      .collection("ManagerAssignments")
      .doc(firebaseUid)
      .get();
    if (!snapshot.exists) return null;

    const assignment = snapshot.data();
    const propertySnapshot = await snapshot.ref
      .collection("properties")
      .get();
    const properties = propertySnapshot.docs.map((doc) => {
      const item = doc.data();
      if (item.property_id !== doc.id || typeof item.owner_id !== "string") {
        return null;
      }
      return { propertyId: doc.id, ownerId: item.owner_id };
    });

    return {
      firebaseUid: assignment.firebase_uid,
      userId: assignment.user_id,
      ownerId: assignment.owner_id,
      status: assignment.status,
      accountStatus: assignment.account_status,
      email: assignment.email,
      topLevelPropertyIds: assignment.property_ids,
      properties,
      propertyIds: properties.map((item) => item?.propertyId ?? null),
      permissions: assignment.permissions,
    };
  }

  async findLinkedTenantProfiles(userDocumentId) {
    // Query the single-field user_id index, then filter link_status in code.
    // This avoids requiring a new composite index and only reads this user's
    // business profiles. Tenant document ID is the business Tenant ID.
    const snapshot = await this.db
      .collection("Tenants")
      .where("user_id", "==", userDocumentId)
      .get();

    return snapshot.docs
      .filter((doc) => {
        const data = doc.data();
        return (
          data.link_status === "LINKED" &&
          data.user_id === userDocumentId &&
          typeof data.owner_id === "string" &&
          data.owner_id.length > 0 &&
          (!Object.hasOwn(data, "tenant_id") || data.tenant_id === doc.id)
        );
      })
      .map((doc) => ({
        tenantId: doc.id,
        ownerId: doc.data().owner_id,
      }));
  }

  async findPropertyOwnerId(propertyId) {
    const snapshot = await this.db.collection("Properties").doc(propertyId).get();
    return snapshot.exists && typeof snapshot.data().owner_id === "string"
      ? snapshot.data().owner_id
      : null;
  }
}

module.exports = { ACTIVE, UserRepository };
