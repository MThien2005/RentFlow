const ACTIVE = "ACTIVE";
const ROLES = new Set(["OWNER", "MANAGER", "TENANT"]);
const MANAGER_PERMISSIONS = new Set([
  "rooms",
  "tenants",
  "contracts",
  "bills",
  "maintenance",
  "revenue",
  "services",
  "utilityReadings",
]);

class AuthServiceError extends Error {
  constructor(code, message, status = 403) {
    super(message);
    this.name = "AuthServiceError";
    this.code = code;
    this.status = status;
  }
}

class AuthService {
  constructor(userRepository) {
    this.users = userRepository;
  }

  async resolveBusinessUser(firebaseUid) {
    const identity = await this.users.findIdentityByFirebaseUid(firebaseUid);
    if (!identity) {
      throw new AuthServiceError(
        "BUSINESS_PROFILE_NOT_FOUND",
        "No active RentFlow profile is linked to this account.",
      );
    }
    if (identity.accountStatus !== ACTIVE) {
      throw new AuthServiceError(
        "ACCOUNT_INACTIVE",
        "This RentFlow account is not active.",
      );
    }
    if (!ROLES.has(identity.role)) {
      throw new AuthServiceError("ROLE_NOT_SUPPORTED", "Account role is not supported.");
    }

    const result = {
      firebaseUid: identity.firebaseUid,
      userDocumentId: identity.userDocumentId,
      userId: identity.userId,
      displayName: identity.fullName,
      role: identity.role,
      accountStatus: ACTIVE,
      ownerId: null,
      tenantProfiles: [],
      manager: null,
    };

    if (identity.role === "OWNER") {
      // RentFlow's Owner-owned documents use the authenticated Firebase UID
      // as owner_id. The Users document ID may be different.
      result.ownerId = firebaseUid;
      return result;
    }

    if (identity.role === "MANAGER") {
      result.manager = await this._resolveManager(identity);
      result.ownerId = result.manager.ownerId;
      return result;
    }

    result.tenantProfiles = await this.users.findLinkedTenantProfiles(
      identity.userDocumentId,
    );
    result.ownerIds = [...new Set(result.tenantProfiles.map((profile) => profile.ownerId))];
    return result;
  }

  async _resolveManager(identity) {
    const assignment = await this.users.findManagerAssignment(identity.firebaseUid);
    if (
      !assignment ||
      assignment.firebaseUid !== identity.firebaseUid ||
      assignment.userId !== identity.userId ||
      assignment.status !== ACTIVE ||
      assignment.accountStatus !== ACTIVE ||
      typeof assignment.ownerId !== "string" ||
      !assignment.ownerId ||
      assignment.ownerId === identity.firebaseUid
    ) {
      throw new AuthServiceError(
        "MANAGER_ASSIGNMENT_INACTIVE",
        "This Manager assignment is missing, inactive, or inconsistent.",
      );
    }

    const storedPropertyIds = assignment.propertyIds;
    const topLevelPropertyIds = assignment.topLevelPropertyIds;
    if (
      !Array.isArray(storedPropertyIds) ||
      storedPropertyIds.length === 0 ||
      storedPropertyIds.some((item) => typeof item !== "string" || !item) ||
      new Set(storedPropertyIds).size !== storedPropertyIds.length ||
      !Array.isArray(topLevelPropertyIds) ||
      !sameSet(storedPropertyIds, topLevelPropertyIds) ||
      !Array.isArray(assignment.properties) ||
      assignment.properties.some(
        (item) => !item || typeof item.propertyId !== "string",
      ) ||
      !sameSet(
        storedPropertyIds,
        assignment.properties.map((item) => item.propertyId),
      )
    ) {
      throw new AuthServiceError(
        "MANAGER_SCOPE_INVALID",
        "This Manager assignment has an invalid property scope.",
      );
    }

    for (const item of assignment.properties) {
      if (item.ownerId !== assignment.ownerId) {
        throw new AuthServiceError(
          "MANAGER_SCOPE_INVALID",
          "A Manager property assignment has an inconsistent owner.",
        );
      }
      const actualOwnerId = await this.users.findPropertyOwnerId(item.propertyId);
      if (actualOwnerId !== assignment.ownerId) {
        throw new AuthServiceError(
          "MANAGER_SCOPE_INVALID",
          "A Manager property is missing or does not belong to the assigned Owner.",
        );
      }
    }

    if (
      !Array.isArray(assignment.permissions) ||
      assignment.permissions.some((permission) => !MANAGER_PERMISSIONS.has(permission))
    ) {
      throw new AuthServiceError(
        "MANAGER_PERMISSIONS_INVALID",
        "This Manager assignment contains unsupported permissions.",
      );
    }

    return {
      ownerId: assignment.ownerId,
      propertyIds: [...storedPropertyIds],
      permissions: [...new Set(assignment.permissions)],
    };
  }

  async canAccessProperty(businessUser, propertyId) {
    if (typeof propertyId !== "string" || !propertyId || propertyId.includes("/")) {
      return false;
    }
    const ownerId = await this.users.findPropertyOwnerId(propertyId);
    if (!ownerId) return false;
    if (businessUser.role === "OWNER") {
      return ownerId === businessUser.firebaseUid;
    }
    return (
      businessUser.role === "MANAGER" &&
      ownerId === businessUser.ownerId &&
      businessUser.manager.propertyIds.includes(propertyId)
    );
  }
}

function sameSet(left, right) {
  return (
    Array.isArray(right) &&
    left.length === right.length &&
    new Set(left).size === left.length &&
    new Set(right).size === right.length &&
    left.every((value) => right.includes(value))
  );
}

module.exports = { AuthService, AuthServiceError, MANAGER_PERMISSIONS };
