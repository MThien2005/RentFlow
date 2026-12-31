class LifecycleService {
  constructor(repository) { this.repository = repository; }

  deleteOrArchiveProperty(propertyId, user) {
    assertOwner(user); assertId(propertyId, "propertyId");
    return this.repository.removeOrArchiveProperty({ propertyId, ownerId: user.ownerId, actorUid: user.firebaseUid });
  }

  deleteOrArchiveRoom(roomId, user, archive = false) {
    assertOwner(user); assertId(roomId, "roomId");
    return this.repository.removeOrArchiveRoom({ roomId, ownerId: user.ownerId, actorUid: user.firebaseUid, archive });
  }

  deleteOrArchiveTenant(tenantId, user) {
    assertOwner(user); assertId(tenantId, "tenantId");
    return this.repository.removeOrArchiveTenant({ tenantId, ownerId: user.ownerId, actorUid: user.firebaseUid });
  }

  deleteUnusedUtilityReading(readingId, propertyId, user) {
    if (!user || !["OWNER", "MANAGER"].includes(user.role) || !user.firebaseUid || !user.ownerId) {
      const error = new Error("Tài khoản không được phép quản lý chỉ số."); error.code = "UTILITY_PERMISSION_REQUIRED"; error.status = 403; throw error;
    }
    assertId(readingId, "readingId"); assertId(propertyId, "propertyId");
    return this.repository.deleteUnusedUtilityReading({ readingId, propertyId, ownerId: user.ownerId, actorUid: user.firebaseUid });
  }

  removeOrArchiveService(serviceId, user) {
    assertOwner(user); assertId(serviceId, "serviceId");
    return this.repository.removeOrArchiveService({ serviceId, ownerId: user.ownerId, actorUid: user.firebaseUid });
  }

  removeOrArchiveUtilityRate(rateId, propertyId, user) {
    assertOwner(user); assertId(rateId, "rateId"); assertId(propertyId, "propertyId");
    return this.repository.removeOrArchiveUtilityRate({ rateId, propertyId, ownerId: user.ownerId, actorUid: user.firebaseUid });
  }

  hidePersonalNotification(notificationId, user) {
    if (!user || !["OWNER", "MANAGER", "TENANT"].includes(user.role) || !user.firebaseUid || !user.userDocumentId) {
      const error = new Error("Không xác minh được tài khoản thông báo."); error.code = "NOTIFICATION_ACCOUNT_REQUIRED"; error.status = 403; throw error;
    }
    assertId(notificationId, "notificationId");
    return this.repository.hidePersonalNotification({ notificationId, user, actorUid: user.firebaseUid });
  }

  cancelPendingMaintenance(requestId, user) {
    assertTenant(user); assertId(requestId, "requestId");
    return this.repository.cancelPendingMaintenance({
      requestId, tenantUserId: user.userDocumentId, actorUid: user.firebaseUid,
    });
  }
}

function assertOwner(user) {
  if (!user || user.role !== "OWNER" || user.ownerId !== user.firebaseUid) {
    const error = new Error("Chỉ Owner sở hữu dữ liệu mới được thực hiện thao tác này."); error.code = "OWNER_REQUIRED"; error.status = 403; throw error;
  }
}
function assertTenant(user) {
  if (!user || user.role !== "TENANT" || !user.userDocumentId || !user.firebaseUid) {
    const error = new Error("Chỉ tài khoản Tenant đã xác thực mới được thao tác."); error.code = "TENANT_REQUIRED"; error.status = 403; throw error;
  }
}
function assertId(value, label) {
  if (typeof value !== "string" || !value || value.length > 1500 || value.includes("/")) {
    const error = new Error(`${label} không hợp lệ.`); error.code = "IDENTIFIER_INVALID"; error.status = 400; throw error;
  }
}
module.exports = { LifecycleService };
