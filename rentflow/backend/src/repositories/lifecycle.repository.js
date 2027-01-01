const { FieldValue } = require("firebase-admin/firestore");

/** Safe lifecycle operations. Each command re-reads ownership and all known
 * dependencies in the same transaction immediately before changing data. */
class LifecycleRepository {
  constructor(db) { this.db = db; }

  async removeOrArchiveTenant({ tenantId, ownerId, actorUid }) {
    const tenantRef = this.db.collection("Tenants").doc(tenantId);
    const auditRef = this.db.collection("DataLifecycleAudits").doc();
    return this.db.runTransaction(async (tx) => {
      const tenant = await tx.get(tenantRef);
      if (!tenant.exists || tenant.get("tenant_id") !== tenantId ||
          tenant.get("owner_id") !== ownerId || ownerId !== actorUid) throw notFound();

      const contractsQuery = this.db.collection("Contracts").where("tenant_id", "==", tenantId);
      const representativeContractsQuery = this.db.collection("Contracts").where("representative_tenant_id", "==", tenantId);
      const invoicesQuery = this.db.collection("Invoices").where("tenant_id", "==", tenantId);
      const paymentsQuery = this.db.collection("PaymentTransactions").where("tenant_id", "==", tenantId);
      const maintenanceQuery = this.db.collection("MaintenanceRequests").where("tenant_id", "==", tenantId);
      const invitationsQuery = this.db.collection("TenantLinkInvitations").where("tenant_id", "==", tenantId);
      // The phone index is already scoped beneath its Owner. Query that exact
      // subcollection so this lifecycle transaction does not depend on a
      // collection-group index being deployed in every environment.
      const phoneIndexesQuery = this.db.collection("OwnerTenantPhoneIndexes")
        .doc(ownerId).collection("phones").where("tenant_id", "==", tenantId);
      const [contracts, representativeContracts, invoices, payments, maintenance, invitations, phoneIndexes] = await Promise.all([
        tx.get(contractsQuery), tx.get(representativeContractsQuery), tx.get(invoicesQuery), tx.get(paymentsQuery),
        tx.get(maintenanceQuery), tx.get(invitationsQuery), tx.get(phoneIndexesQuery),
      ]);

      const allContracts = new Map([...contracts.docs, ...representativeContracts.docs].map((doc) => [doc.id, doc]));
      if ([...allContracts.values()].some((doc) => doc.get("contract_status") === "ACTIVE")) {
        throw conflict("TENANT_HAS_ACTIVE_CONTRACT", "Hồ sơ còn hợp đồng đang hiệu lực; hãy thanh lý hợp đồng trước.");
      }
      if (invoices.docs.some((doc) => {
        const remaining = doc.get("remaining_amount");
        return Number.isSafeInteger(remaining) ? remaining > 0 : doc.get("payment_status") !== "PAID" && doc.get("invoice_status") !== "PAID";
      })) {
        throw conflict("TENANT_HAS_UNPAID_OR_UNVERIFIED_INVOICE", "Hồ sơ còn hóa đơn chưa thanh toán hoặc chưa xác minh được trạng thái.");
      }
      if (maintenance.docs.some((doc) => ["PENDING", "PROCESSING"].includes(doc.get("request_status")))) {
        throw conflict("TENANT_HAS_OPEN_MAINTENANCE", "Hồ sơ còn yêu cầu sửa chữa đang xử lý.");
      }
      if (invitations.docs.some((doc) => ["PENDING", "CLAIMED"].includes(doc.get("status")))) {
        throw conflict("TENANT_HAS_OPEN_INVITATION", "Hồ sơ còn lời mời liên kết đang xử lý; hãy thu hồi hoặc hoàn tất lời mời trước.");
      }
      if (tenant.get("profile_status") === "ARCHIVED") {
        return { action: "ARCHIVED", tenantId, idempotent: true };
      }

      const phoneHash = tenant.get("phone_index_hash");
      let phoneIndexRef = null;
      let phoneIndex = null;
      if (phoneIndexes.docs.some((doc) => {
        const segments = doc.ref.path.split("/");
        return segments.length !== 4 || segments[0] !== "OwnerTenantPhoneIndexes" ||
          segments[1] !== ownerId || segments[2] !== "phones" ||
          (phoneHash != null && segments[3] !== phoneHash);
      }) || phoneIndexes.size > 1) {
        throw conflict("TENANT_PHONE_INDEX_CONFLICT", "Có chỉ mục số điện thoại bị trùng hoặc sai Owner.");
      }
      if (phoneHash == null && phoneIndexes.size === 1) {
        phoneIndexRef = phoneIndexes.docs[0].ref;
        phoneIndex = phoneIndexes.docs[0];
      }
      if (phoneHash != null) {
        if (typeof phoneHash !== "string" || !/^[a-f0-9]{64}$/.test(phoneHash)) {
          throw conflict("TENANT_PHONE_INDEX_INVALID", "Không thể xác minh chỉ mục số điện thoại của hồ sơ.");
        }
        phoneIndexRef = this.db.collection("OwnerTenantPhoneIndexes").doc(ownerId).collection("phones").doc(phoneHash);
        phoneIndex = await tx.get(phoneIndexRef);
        if (phoneIndex.exists && phoneIndex.get("tenant_id") !== tenantId) {
          throw conflict("TENANT_PHONE_INDEX_CONFLICT", "Chỉ mục số điện thoại đang trỏ tới hồ sơ khác.");
        }
      }

      const hasHistory = allContracts.size > 0 || invoices.size > 0 || payments.size > 0 ||
        maintenance.size > 0 || invitations.size > 0 || tenant.get("user_id") != null;
      if (hasHistory) {
        tx.update(tenantRef, {
          profile_status: "ARCHIVED",
          archived_at: FieldValue.serverTimestamp(),
          archived_by: actorUid,
          updated_at: FieldValue.serverTimestamp(),
        });
        tx.create(auditRef, {
          event_type: "TENANT_PROFILE_ARCHIVED", target_id: tenantId,
          owner_id: ownerId, actor_uid: actorUid, occurred_at: FieldValue.serverTimestamp(),
        });
        return { action: "ARCHIVED", tenantId, auditId: auditRef.id, idempotent: false };
      }

      tx.delete(tenantRef);
      if (phoneIndex?.exists) tx.delete(phoneIndexRef);
      tx.create(auditRef, {
        event_type: "TENANT_PROFILE_DELETED", target_id: tenantId,
        owner_id: ownerId, actor_uid: actorUid, occurred_at: FieldValue.serverTimestamp(),
      });
      return { action: "DELETED", tenantId, auditId: auditRef.id, idempotent: false };
    });
  }

  async deleteUnusedUtilityReading({ readingId, propertyId, ownerId, actorUid }) {
    const db = this.db;
    const readingRef = db.collection("UtilityReadings").doc(readingId);
    const lockRef = (roomId, type) => db.collection("UtilityReadingLocks").doc(`${roomId}_${type}`);
    const auditRef = db.collection("DataLifecycleAudits").doc();
    return db.runTransaction(async (tx) => {
      const reading = await tx.get(readingRef);
      if (!reading.exists) return { action: "NOT_FOUND", readingId, idempotent: true };
      const data = reading.data();
      const roomId = data.room_id;
      const utilityType = data.utility_type;
      if (data.property_id !== propertyId || !["ELECTRICITY", "WATER"].includes(utilityType) ||
          typeof roomId !== "string" || !roomId || typeof data.owner_id === "string" && data.owner_id !== ownerId) {
        throw notFound();
      }
      const propertyRef = db.collection("Properties").doc(propertyId);
      const roomRef = db.collection("Rooms").doc(roomId);
      const previousId = data.previous_reading_id;
      const lockDocument = await tx.get(lockRef(roomId, utilityType));
      const [property, room, invoices, details, adjustments, laterReadings] = await Promise.all([
        tx.get(propertyRef), tx.get(roomRef),
        tx.get(db.collection("Invoices").where("room_id", "==", roomId)),
        tx.get(db.collection("InvoiceDetails").where("utility_reading_id", "==", readingId)),
        tx.get(db.collection("UtilityReadingAdjustments").where("target_reading_id", "==", readingId)),
        tx.get(db.collection("UtilityReadings").where("previous_reading_id", "==", readingId)),
      ]);
      if (!property.exists || property.get("owner_id") !== ownerId || !room.exists || room.get("property_id") !== propertyId) throw notFound();
      const invoiceReferencesReading = invoices.docs.some((invoice) => {
        const data = invoice.data();
        return (Array.isArray(data.utility_reading_ids) && data.utility_reading_ids.includes(readingId)) ||
          (Array.isArray(data.line_items) && data.line_items.some((line) => line?.utility_reading_id === readingId));
      });
      if (invoiceReferencesReading || details.size) throw conflict("UTILITY_READING_INVOICED", "Không thể xóa chỉ số đã được hóa đơn tham chiếu.");
      if (adjustments.size) throw conflict("UTILITY_READING_AUDITED", "Không thể xóa chỉ số đã có lịch sử điều chỉnh.");
      if (laterReadings.size) throw conflict("UTILITY_READING_CHAINED", "Không thể xóa chỉ số đã được kỳ sau sử dụng.");
      if (lockDocument.exists && lockDocument.get("current_reading_id") !== readingId) throw conflict("UTILITY_READING_LOCK_CONFLICT", "Khóa công tơ không khớp bản ghi; cần kiểm tra dữ liệu trước khi xóa.");
      if (lockDocument.exists && typeof previousId === "string" && previousId) {
        const previousRef = db.collection("UtilityReadings").doc(previousId);
        const previous = await tx.get(previousRef);
        if (!previous.exists || previous.get("room_id") !== roomId || previous.get("utility_type") !== utilityType || previous.get("property_id") !== propertyId) {
          throw conflict("UTILITY_READING_PREVIOUS_INVALID", "Không thể khôi phục khóa công tơ về kỳ trước một cách an toàn.");
        }
        tx.update(lockRef(roomId, utilityType), { current_reading_id: previousId, updated_at: FieldValue.serverTimestamp() });
      } else if (lockDocument.exists) {
        tx.delete(lockRef(roomId, utilityType));
      }
      tx.delete(readingRef);
      tx.create(auditRef, { event_type: "UTILITY_READING_DELETED", target_id: readingId, owner_id: ownerId,
        property_id: propertyId, room_id: roomId, utility_type: utilityType, actor_uid: actorUid,
        occurred_at: FieldValue.serverTimestamp() });
      return { action: "DELETED", readingId, auditId: auditRef.id };
    });
  }

  async removeOrArchiveService({ serviceId, ownerId, actorUid }) {
    const ref = this.db.collection("Services").doc(serviceId);
    const auditRef = this.db.collection("DataLifecycleAudits").doc();
    return this.db.runTransaction(async (tx) => {
      const service = await tx.get(ref);
      if (!service.exists || service.get("owner_id") !== ownerId || ownerId !== actorUid) throw notFound();
      const [applications, details] = await Promise.all([
        tx.get(this.db.collection("AppliedServices").where("service_id", "==", serviceId)),
        tx.get(this.db.collection("InvoiceDetails").where("service_id", "==", serviceId)),
      ]);
      const invoices = await tx.get(this.db.collection("Invoices").where("owner_id", "==", ownerId));
      const embeddedInvoiceReference = invoices.docs.some((invoice) =>
        Array.isArray(invoice.get("line_items")) &&
        invoice.get("line_items").some((line) => line?.service_id === serviceId),
      );
      const hasHistory = !applications.empty || !details.empty || embeddedInvoiceReference;
      if (hasHistory) {
        const now = FieldValue.serverTimestamp();
        for (const application of applications.docs) {
          if (application.get("effective_to") == null) tx.update(application.ref, { effective_to: now });
        }
        tx.update(ref, { service_status: "PAUSED", updated_by: actorUid, updated_at: now });
        tx.create(auditRef, { event_type: "SERVICE_ARCHIVED", target_id: serviceId, owner_id: ownerId, actor_uid: actorUid, occurred_at: now });
        return { action: "ARCHIVED", serviceId, auditId: auditRef.id };
      }
      tx.delete(ref);
      tx.create(auditRef, { event_type: "SERVICE_DELETED", target_id: serviceId, owner_id: ownerId, actor_uid: actorUid, occurred_at: FieldValue.serverTimestamp() });
      return { action: "DELETED", serviceId, auditId: auditRef.id };
    });
  }

  async removeOrArchiveUtilityRate({ rateId, propertyId, ownerId, actorUid }) {
    const db = this.db;
    const rateRef = db.collection("UtilityRates").doc(rateId);
    const lockRef = (type) => db.collection("Properties").doc(propertyId).collection("UtilityRateLocks").doc(type);
    const auditRef = db.collection("DataLifecycleAudits").doc();
    return db.runTransaction(async (tx) => {
      const rate = await tx.get(rateRef);
      if (!rate.exists || rate.get("property_id") !== propertyId || rate.get("owner_id") !== ownerId || ownerId !== actorUid) throw notFound();
      const type = rate.get("utility_type");
      if (!["ELECTRICITY", "WATER"].includes(type)) throw conflict("UTILITY_RATE_INVALID", "Không xác minh được loại đơn giá.");
      const propertyRef = db.collection("Properties").doc(propertyId);
      const currentLockRef = lockRef(type);
      const [property, lock, details, readings, invoices] = await Promise.all([
        tx.get(propertyRef), tx.get(currentLockRef),
        tx.get(db.collection("InvoiceDetails").where("utility_rate_id", "==", rateId)),
        tx.get(db.collection("UtilityReadings").where("utility_rate_id", "==", rateId)),
        tx.get(db.collection("Invoices").where("property_id", "==", propertyId)),
      ]);
      if (!property.exists || property.get("owner_id") !== ownerId) throw notFound();
      const invoiceReference = invoices.docs.some((invoice) => Array.isArray(invoice.get("line_items")) && invoice.get("line_items").some((line) => line?.utility_rate_id === rateId));
      const used = !details.empty || !readings.empty || invoiceReference;
      const active = rate.get("effective_to") == null;
      const lockCurrent = lock.exists && lock.get("current_rate_id") === rateId;
      if (active && !lockCurrent) throw conflict("UTILITY_RATE_LOCK_CONFLICT", "Khóa đơn giá không khớp; cần kiểm tra dữ liệu trước khi thay đổi.");
      const now = FieldValue.serverTimestamp();
      if (used) {
        if (active) {
          tx.update(rateRef, { effective_to: now, updated_by: actorUid, updated_at: now });
          tx.set(currentLockRef, { owner_id: ownerId, property_id: propertyId, utility_type: type,
            current_rate_id: null, previous_rate_id: rateId, updated_at: now }, { merge: true });
        }
        tx.create(auditRef, { event_type: "UTILITY_RATE_ARCHIVED", target_id: rateId, owner_id: ownerId,
          property_id: propertyId, utility_type: type, actor_uid: actorUid, occurred_at: now });
        return { action: "ARCHIVED", rateId, auditId: auditRef.id };
      }
      if (active) {
        const previousId = lock.get("previous_rate_id");
        if (previousId != null) {
          const previousRef = db.collection("UtilityRates").doc(previousId);
          const previous = await tx.get(previousRef);
          if (!previous.exists || previous.get("property_id") !== propertyId || previous.get("owner_id") !== ownerId || previous.get("utility_type") !== type) {
            throw conflict("UTILITY_RATE_PREVIOUS_INVALID", "Không thể khôi phục đơn giá trước đó an toàn.");
          }
          tx.update(previousRef, { effective_to: null, updated_by: actorUid, updated_at: now });
          tx.update(currentLockRef, { current_rate_id: previousId, previous_rate_id: null, updated_at: now });
        } else if (lock.exists) tx.delete(currentLockRef);
      }
      tx.delete(rateRef);
      tx.create(auditRef, { event_type: "UTILITY_RATE_DELETED", target_id: rateId, owner_id: ownerId,
        property_id: propertyId, utility_type: type, actor_uid: actorUid, occurred_at: now });
      return { action: "DELETED", rateId, auditId: auditRef.id };
    });
  }

  async hidePersonalNotification({ notificationId, user, actorUid }) {
    const notificationRef = this.db.collection("Notifications").doc(notificationId);
    const auditRef = this.db.collection("DataLifecycleAudits").doc();
    return this.db.runTransaction(async (tx) => {
      const notification = await tx.get(notificationRef);
      if (notification.exists) {
        const data = notification.data();
        const isOwn = user.role === "MANAGER"
          ? data.recipient_manager_id === actorUid
          : data.recipient_user_id === user.userDocumentId || (user.role === "OWNER" && data.recipient_user_id === actorUid);
        if (!isOwn) throw notFound();
        tx.delete(notificationRef);
        tx.create(auditRef, { event_type: "PERSONAL_NOTIFICATION_DELETED", target_id: notificationId,
          owner_id: user.ownerId || null, actor_uid: actorUid, occurred_at: FieldValue.serverTimestamp() });
        return { action: "DELETED", notificationId, auditId: auditRef.id };
      }
      if (user.role !== "MANAGER" || !user.manager) throw notFound();
      const parsed = this._managerNotificationSource(notificationId);
      if (!parsed) throw notFound();
      const sourceRef = this.db.collection(parsed.collection).doc(parsed.sourceId);
      const source = await tx.get(sourceRef);
      if (!source.exists) throw notFound();
      const data = source.data();
      const propertyId = data.property_id;
      const requiredPermission = parsed.permission;
      const expectedStatus = parsed.collection === "MaintenanceRequests"
        ? (data.request_status === "PENDING" ? "REQUEST_CREATED" : data.request_status)
        : parsed.collection === "Invoices"
          ? (parsed.status === "ISSUED" ? "ISSUED" : `PAYMENT_${data.last_payment_transaction_id}`)
          : (parsed.status === "CREATED" ? "CREATED" : data.contract_status);
      const validSourceState = parsed.collection === "MaintenanceRequests"
        ? parsed.status === expectedStatus && data.request_id === parsed.sourceId
        : parsed.collection === "Invoices"
          ? data.invoice_id === parsed.sourceId && expectedStatus === parsed.status
          : data.contract_id === parsed.sourceId && expectedStatus === parsed.status;
      if (!validSourceState || !user.manager.propertyIds.includes(propertyId) || !user.manager.permissions.includes(requiredPermission) || data.owner_id !== user.ownerId) throw notFound();
      const markerRef = this.db.collection("ManagerNotificationReads").doc(actorUid).collection("items").doc(notificationId);
      const current = await tx.get(markerRef);
      if (current.exists && current.get("source_status") === `HIDDEN:${parsed.status}`) return { action: "HIDDEN", notificationId, idempotent: true };
      tx.set(markerRef, { notification_id: notificationId, manager_id: actorUid, is_read: true,
        read_at: FieldValue.serverTimestamp(), source_collection: parsed.collection,
        source_id: parsed.sourceId, source_status: `HIDDEN:${parsed.status}` });
      tx.create(auditRef, { event_type: "PERSONAL_NOTIFICATION_HIDDEN", target_id: notificationId,
        owner_id: user.ownerId, actor_uid: actorUid, occurred_at: FieldValue.serverTimestamp() });
      return { action: "HIDDEN", notificationId, auditId: auditRef.id };
    });
  }

  _managerNotificationSource(id) {
    const patterns = [
      { marker: "_MANAGER_MAINTENANCE_", collection: "MaintenanceRequests", permission: "maintenance" },
      { marker: "_MANAGER_INVOICE_", collection: "Invoices", permission: "bills" },
      { marker: "_MANAGER_CONTRACT_", collection: "Contracts", permission: "contracts" },
    ];
    for (const pattern of patterns) {
      const at = id.lastIndexOf(pattern.marker);
      if (at > 0) return { ...pattern, sourceId: id.slice(0, at), status: id.slice(at + pattern.marker.length) };
    }
    return null;
  }

  async cancelPendingMaintenance({ requestId, tenantUserId, actorUid }) {
    const requestRef = this.db.collection("MaintenanceRequests").doc(requestId);
    const auditRef = this.db.collection("DataLifecycleAudits").doc();
    return this.db.runTransaction(async (tx) => {
      const request = await tx.get(requestRef);
      if (!request.exists) throw notFound();
      const tenantId = request.get("tenant_id");
      if (typeof tenantId !== "string" || !tenantId || tenantId.includes("/")) {
        throw conflict("MAINTENANCE_TENANT_INVALID", "Không xác minh được hồ sơ thuê của yêu cầu.");
      }
      const tenantRef = this.db.collection("Tenants").doc(tenantId);
      const tenant = await tx.get(tenantRef);
      if (!tenant.exists || tenant.get("tenant_id") !== tenantId ||
          tenant.get("user_id") !== tenantUserId || tenant.get("link_status") !== "LINKED") {
        throw notFound();
      }
      const ownerId = tenant.get("owner_id");
      const propertyId = request.get("property_id");
      const roomId = request.get("room_id");
      if (typeof ownerId !== "string" || !ownerId || typeof propertyId !== "string" || !propertyId ||
          typeof roomId !== "string" || !roomId || propertyId.includes("/") || roomId.includes("/")) {
        throw conflict("MAINTENANCE_SCOPE_INVALID", "Không xác minh được phạm vi nhà và phòng của yêu cầu.");
      }
      const propertyRef = this.db.collection("Properties").doc(propertyId);
      const roomRef = this.db.collection("Rooms").doc(roomId);
      const contractsQuery = this.db.collection("Contracts")
        .where("tenant_id", "==", tenantId).where("property_id", "==", propertyId)
        .where("room_id", "==", roomId);
      const [property, room, contracts] = await Promise.all([
        tx.get(propertyRef), tx.get(roomRef), tx.get(contractsQuery),
      ]);
      if (!property.exists || property.get("owner_id") !== ownerId ||
          !room.exists || room.get("property_id") !== propertyId || contracts.empty) {
        throw notFound();
      }
      if (request.get("request_status") === "CANCELLED") {
        return { action: "CANCELLED", requestId, idempotent: true };
      }
      if (request.get("request_status") !== "PENDING") {
        throw conflict("MAINTENANCE_NOT_CANCELLABLE", "Chỉ yêu cầu đang chờ tiếp nhận mới có thể hủy.");
      }
      const noticeRef = this.db.collection("Notifications").doc(`${requestId}_MAINTENANCE_OWNER`);
      const notice = await tx.get(noticeRef);
      if (typeof ownerId !== "string" || !ownerId) {
        throw conflict("MAINTENANCE_OWNER_INVALID", "Không xác minh được Owner của yêu cầu.");
      }
      const now = FieldValue.serverTimestamp();
      tx.update(requestRef, {
        request_status: "CANCELLED", updated_at: now,
        cancelled_at: now, cancelled_by: actorUid,
      });
      tx.set(noticeRef, {
        notification_id: noticeRef.id, notification_type: "MAINTENANCE_STATUS_UPDATED",
        recipient_user_id: ownerId, recipient_role: "OWNER", owner_id: ownerId,
        tenant_id: tenantId, maintenance_request_id: requestId,
        title: "Yêu cầu sửa chữa đã hủy",
        body: "Người thuê đã hủy yêu cầu trước khi tiếp nhận.",
        is_read: false, read_at: null, created_at: now,
      }, { merge: notice.exists });
      tx.create(auditRef, {
        event_type: "MAINTENANCE_REQUEST_CANCELLED", target_id: requestId,
        owner_id: tenant.get("owner_id"), tenant_id: tenantId,
        actor_uid: actorUid, occurred_at: now,
      });
      return { action: "CANCELLED", requestId, auditId: auditRef.id, idempotent: false };
    });
  }

  async removeOrArchiveProperty({ propertyId, ownerId, actorUid }) {
    const db = this.db;
    const auditRef = db.collection("DataLifecycleAudits").doc();
    const propertyRef = db.collection("Properties").doc(propertyId);
    const roomsQuery = db.collection("Rooms").where("property_id", "==", propertyId);
    const contractsQuery = db.collection("Contracts").where("property_id", "==", propertyId);
    const invoicesQuery = db.collection("Invoices").where("property_id", "==", propertyId);
    const ratesQuery = db.collection("UtilityRates").where("property_id", "==", propertyId);
    const servicesQuery = db.collection("Services").where("property_id", "==", propertyId);
    const repairsQuery = db.collection("MaintenanceRequests").where("property_id", "==", propertyId);
    // Query the small, Owner-scoped root collections and inspect only the
    // matching nested membership document. A filtered collectionGroup query
    // would require a production index deployment and failed on Staging.
    const assignmentsQuery = db.collection("ManagerAssignments")
      .where("owner_id", "==", ownerId).limit(100);
    const invitationsQuery = db.collection("ManagerInvitations")
      .where("owner_id", "==", ownerId).limit(100);
    const readingsQuery = db.collection("UtilityReadings").where("property_id", "==", propertyId);
    const paymentsQuery = db.collection("PaymentTransactions").where("property_id", "==", propertyId);
    return db.runTransaction(async (tx) => {
      const [property, rooms, contracts, invoices, payments, rates, services, repairs, assignments, invitations, readings, rateLocks] = await Promise.all([
        tx.get(propertyRef), tx.get(roomsQuery), tx.get(contractsQuery), tx.get(invoicesQuery),
        tx.get(paymentsQuery), tx.get(ratesQuery), tx.get(servicesQuery), tx.get(repairsQuery), tx.get(assignmentsQuery),
        tx.get(invitationsQuery), tx.get(readingsQuery), tx.get(propertyRef.collection("UtilityRateLocks")),
      ]);
      if (!property.exists || property.get("owner_id") !== ownerId || ownerId !== actorUid) throw notFound();
      if (assignments.size === 100 || invitations.size === 100) {
        throw conflict("PROPERTY_MANAGER_SCOPE_REVIEW_REQUIRED", "Có quá nhiều phân công để xác minh an toàn; hãy thu hồi hoặc rà soát trước khi xóa nhà trọ.");
      }
      const managerScopeRoots = [
        ...assignments.docs.map((doc) => ({ kind: "ASSIGNMENT", doc })),
        ...invitations.docs.map((doc) => ({ kind: "INVITATION", doc })),
      ];
      const nestedScopes = await Promise.all(managerScopeRoots.map(({ doc }) =>
        tx.get(doc.ref.collection("properties").doc(propertyId)),
      ));
      const hasManagerScope = managerScopeRoots.some(({ doc }, index) => {
        const nested = nestedScopes[index];
        const propertyIds = doc.get("property_ids");
        const rootIncludesProperty = Array.isArray(propertyIds) && propertyIds.includes(propertyId);
        const nestedIncludesProperty = nested.exists && nested.get("property_id") === propertyId && nested.get("owner_id") === ownerId;
        return doc.get("owner_id") === ownerId && (rootIncludesProperty || nestedIncludesProperty);
      });
      const hasLiveManagerScope = managerScopeRoots.some(({ kind, doc }, index) => {
        const nested = nestedScopes[index];
        const propertyIds = doc.get("property_ids");
        const scopeExists = (Array.isArray(propertyIds) && propertyIds.includes(propertyId)) ||
          (nested.exists && nested.get("property_id") === propertyId && nested.get("owner_id") === ownerId);
        return doc.get("owner_id") === ownerId && scopeExists &&
          (kind === "ASSIGNMENT"
            ? ["ACTIVE", "SUSPENDED"].includes(doc.get("status"))
            : doc.get("status") === "PENDING");
      });
      if (hasLiveManagerScope) {
        throw conflict("PROPERTY_MANAGER_ASSIGNED", "Hãy thu hồi phân công Manager của nhà trọ trước khi lưu trữ.");
      }
      if (rooms.docs.some((doc) => doc.get("room_status") === "OCCUPIED")) {
        throw conflict("PROPERTY_HAS_OCCUPIED_ROOM", "Nhà trọ còn phòng đang có người thuê.");
      }
      if (contracts.docs.some((doc) => doc.get("contract_status") === "ACTIVE")) {
        throw conflict("PROPERTY_HAS_ACTIVE_CONTRACT", "Nhà trọ còn hợp đồng đang hiệu lực; hãy thanh lý hợp đồng trước.");
      }
      if (invoices.docs.some((doc) => Number(doc.get("remaining_amount") || 0) > 0)) {
        throw conflict("PROPERTY_HAS_UNPAID_INVOICE", "Nhà trọ còn hóa đơn chưa thanh toán đủ.");
      }
      if (repairs.docs.some((doc) => ["PENDING", "PROCESSING"].includes(doc.get("request_status")))) {
        throw conflict("PROPERTY_HAS_OPEN_MAINTENANCE", "Nhà trọ còn yêu cầu sửa chữa đang xử lý.");
      }
      const hasHistory = rooms.size > 0 || contracts.size > 0 || invoices.size > 0 || payments.size > 0 || rates.size > 0 || services.size > 0 || repairs.size > 0 || readings.size > 0 || rateLocks.size > 0 || hasManagerScope;
      if (hasHistory) {
        if (property.get("property_status") === "INACTIVE") return { action: "ARCHIVED", propertyId, idempotent: true };
        tx.update(propertyRef, { property_status: "INACTIVE", updated_at: FieldValue.serverTimestamp() });
        tx.create(auditRef, {
          event_type: "PROPERTY_ARCHIVED", target_id: propertyId, owner_id: ownerId,
          actor_uid: actorUid, occurred_at: FieldValue.serverTimestamp(),
        });
        return { action: "ARCHIVED", propertyId, auditId: auditRef.id, idempotent: false };
      }
      tx.delete(propertyRef);
      tx.create(auditRef, {
        event_type: "PROPERTY_DELETED", target_id: propertyId, owner_id: ownerId,
        actor_uid: actorUid, occurred_at: FieldValue.serverTimestamp(),
      });
      return { action: "DELETED", propertyId, auditId: auditRef.id, idempotent: false };
    });
  }

  async removeOrArchiveRoom({ roomId, ownerId, actorUid, archive }) {
    const db = this.db;
    const roomRef = db.collection("Rooms").doc(roomId);
    const auditRef = db.collection("DataLifecycleAudits").doc();
    return db.runTransaction(async (tx) => {
      const room = await tx.get(roomRef);
      if (!room.exists) return { action: "NOT_FOUND", roomId, idempotent: true };
      const propertyId = room.get("property_id");
      if (typeof propertyId !== "string" || !propertyId) throw conflict("ROOM_SCHEMA_INVALID", "Không xác minh được nhà của phòng.");
      const propertyRef = db.collection("Properties").doc(propertyId);
      const lockRef = db.collection("ContractRoomLocks").doc(roomId);
      const contractsQuery = db.collection("Contracts").where("room_id", "==", roomId);
      const invoicesQuery = db.collection("Invoices").where("room_id", "==", roomId);
      const readingsQuery = db.collection("UtilityReadings").where("room_id", "==", roomId);
      const appliedQuery = db.collection("AppliedServices").where("room_id", "==", roomId);
      const repairsQuery = db.collection("MaintenanceRequests").where("room_id", "==", roomId);
      const paymentsQuery = db.collection("PaymentTransactions").where("room_id", "==", roomId);
      const [property, lock, contracts, invoices, payments, readings, applied, repairs] = await Promise.all([
        tx.get(propertyRef), tx.get(lockRef), tx.get(contractsQuery), tx.get(invoicesQuery),
        tx.get(paymentsQuery), tx.get(readingsQuery), tx.get(appliedQuery), tx.get(repairsQuery),
      ]);
      if (!property.exists || property.get("owner_id") !== ownerId || ownerId !== actorUid) throw notFound();
      if (room.get("room_status") === "OCCUPIED" || contracts.docs.some((doc) => doc.get("contract_status") === "ACTIVE")) {
        throw conflict("ROOM_HAS_ACTIVE_CONTRACT", "Phòng còn hợp đồng đang hiệu lực; hãy thanh lý trước.");
      }
      if (invoices.docs.some((doc) => Number(doc.get("remaining_amount") || 0) > 0)) {
        throw conflict("ROOM_HAS_UNPAID_INVOICE", "Phòng còn hóa đơn chưa thanh toán đủ.");
      }
      if (repairs.docs.some((doc) => ["PENDING", "PROCESSING"].includes(doc.get("request_status")))) {
        throw conflict("ROOM_HAS_OPEN_MAINTENANCE", "Phòng còn yêu cầu sửa chữa đang xử lý.");
      }
      if (lock.exists && lock.get("contract_id") != null) throw conflict("ROOM_LOCKED", "Phòng vẫn đang được khóa bởi một hợp đồng.");
      const hasHistory = contracts.size || invoices.size || payments.size || readings.size || applied.size || repairs.size;
      if (archive || hasHistory) {
        if (room.get("archived_at")) return { action: "ARCHIVED", roomId, idempotent: true };
        tx.update(roomRef, { archived_at: FieldValue.serverTimestamp(), archived_by: actorUid, updated_at: FieldValue.serverTimestamp() });
        tx.create(auditRef, {
          event_type: "ROOM_ARCHIVED", target_id: roomId, owner_id: ownerId,
          property_id: propertyId, actor_uid: actorUid, occurred_at: FieldValue.serverTimestamp(),
        });
        return { action: "ARCHIVED", roomId, auditId: auditRef.id, idempotent: false };
      }
      if (lock.exists) tx.delete(lockRef);
      tx.delete(roomRef);
      tx.create(auditRef, {
        event_type: "ROOM_DELETED", target_id: roomId, owner_id: ownerId,
        property_id: propertyId, actor_uid: actorUid, occurred_at: FieldValue.serverTimestamp(),
      });
      return { action: "DELETED", roomId, auditId: auditRef.id, idempotent: false };
    });
  }
}

function conflict(code, message) { const error = new Error(message); error.code = code; error.status = 409; return error; }
function notFound() { const error = new Error("Không tìm thấy đối tượng thuộc Owner hiện tại."); error.code = "RESOURCE_NOT_FOUND"; error.status = 404; return error; }
module.exports = { LifecycleRepository };
