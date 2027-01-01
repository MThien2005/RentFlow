const { FieldValue, Timestamp } = require("firebase-admin/firestore");
const { createHash } = require("node:crypto");
const { businessDate, businessDateTimestamp } = require("../utils/business-date");

class ContractRepository {
  constructor(db) {
    this.db = db;
  }

  contractRef(contractId) {
    return this.db.collection("Contracts").doc(contractId);
  }

  async getActiveRoomRents(propertyId, ownerId) {
    const propertyRef = this.db.collection("Properties").doc(propertyId);
    const propertySnapshot = await propertyRef.get();
    if (!propertySnapshot.exists || propertySnapshot.get("owner_id") !== ownerId) {
      throw notFound();
    }
    const property = propertySnapshot.data();
    if (property.property_status === "INACTIVE" || property.archived_at != null) {
      return [];
    }

    const contracts = await this.db.collection("Contracts")
      .where("property_id", "==", propertyId).get();
    const today = businessDate(new Date());
    const active = contracts.docs.filter((doc) => {
      const contract = doc.data();
      const start = contract.start_date && typeof contract.start_date.toDate === "function"
        ? businessDate(contract.start_date.toDate()) : null;
      const end = contract.end_date && typeof contract.end_date.toDate === "function"
        ? businessDate(contract.end_date.toDate()) : null;
      return contract.owner_id === ownerId && contract.property_id === propertyId &&
        contract.contract_status === "ACTIVE" && contract.archived !== true &&
        typeof contract.room_id === "string" && contract.room_id.length > 0 &&
        typeof contract.tenant_id === "string" && contract.tenant_id.length > 0 &&
        Number.isSafeInteger(contract.monthly_rent) && contract.monthly_rent >= 0 &&
        start && end && start <= today && end >= today;
    });

    const byRoom = new Map();
    for (const contract of active) {
      const roomId = contract.get("room_id");
      const list = byRoom.get(roomId) || [];
      list.push(contract);
      byRoom.set(roomId, list);
    }
    const uniqueCandidates = [...byRoom.entries()]
      .filter(([, docs]) => docs.length === 1)
      .map(([roomId, docs]) => ({ roomId, contract: docs[0] }));
    const verified = await Promise.all(uniqueCandidates.map(async ({ roomId, contract }) => {
      const [roomSnapshot, lockSnapshot] = await Promise.all([
        this.db.collection("Rooms").doc(roomId).get(),
        this.db.collection("ContractRoomLocks").doc(roomId).get(),
      ]);
      const room = roomSnapshot.data();
      const lock = lockSnapshot.data();
      if (!roomSnapshot.exists || !lockSnapshot.exists ||
          room.property_id !== propertyId || room.room_status !== "OCCUPIED" ||
          room.archived_at != null || lock.owner_id !== ownerId ||
          lock.property_id !== propertyId || lock.room_id !== roomId ||
          lock.contract_id !== contract.id) {
        return null;
      }
      return { roomId, contractId: contract.id, monthlyRent: contract.get("monthly_rent") };
    }));
    return verified.filter(Boolean);
  }

  async getTerminationSnapshot(contractId) {
    const contractRef = this.contractRef(contractId);
    const contractSnapshot = await contractRef.get();
    if (!contractSnapshot.exists) return null;
    return this._loadRelated(contractSnapshot);
  }

  async getDeletionPreview(contractId, ownerId) {
    const ref = this.contractRef(contractId);
    const snapshot = await ref.get();
    if (!snapshot.exists || snapshot.get("owner_id") !== ownerId) throw notFound();
    const contract = snapshot.data();
    const refs = this._refs(contractId, contract);
    const [room, lock, summary, invoices, roomInvoices, tenantInvoices, payments, roomPayments, tenantPayments, details, maintenance, roomMaintenance, tenantMaintenance, notices, tenantNotices, invitations, tenantInvitations] = await Promise.all([
      refs.room.get(), refs.lock.get(), refs.summary.get(),
      this.db.collection("Invoices").where("contract_id", "==", contractId).get(),
      this.db.collection("Invoices").where("room_id", "==", contract.room_id).get(),
      this.db.collection("Invoices").where("tenant_id", "==", contract.tenant_id).get(),
      this.db.collection("PaymentTransactions").where("contract_id", "==", contractId).get(),
      this.db.collection("PaymentTransactions").where("room_id", "==", contract.room_id).get(),
      this.db.collection("PaymentTransactions").where("tenant_id", "==", contract.tenant_id).get(),
      this.db.collection("InvoiceDetails").where("contract_id", "==", contractId).get(),
      this.db.collection("MaintenanceRequests").where("contract_id", "==", contractId).get(),
      this.db.collection("MaintenanceRequests").where("room_id", "==", contract.room_id).get(),
      this.db.collection("MaintenanceRequests").where("tenant_id", "==", contract.tenant_id).get(),
      this.db.collection("Notifications").where("contract_id", "==", contractId).get(),
      this.db.collection("Notifications").where("tenant_id", "==", contract.tenant_id).get(),
      this.db.collection("TenantLinkInvitations").where("contract_id", "==", contractId).get(),
      this.db.collection("TenantLinkInvitations").where("tenant_id", "==", contract.tenant_id).get(),
    ]);
    return deletionDecision({ contractId, contract, room, lock, summary, invoices: mergeSnapshots(invoices, roomInvoices, tenantInvoices), payments: mergeSnapshots(payments, roomPayments, tenantPayments), details, maintenance: mergeSnapshots(maintenance, roomMaintenance, tenantMaintenance), notices: mergeSnapshots(notices, tenantNotices), invitations: mergeSnapshots(invitations, tenantInvitations) });
  }

  async updateTerms({ contractId, ownerId, actorUid, request, requestHash }) {
    const ref = this.contractRef(contractId);
    const auditId = `contract-terms-${createHash("sha256")
      .update(`${ownerId}:${contractId}:${requestHash}`).digest("hex")}`;
    const auditRef = this.db.collection("ContractTermsAudits").doc(auditId);
    return this.db.runTransaction(async (tx) => {
      const snapshot = await tx.get(ref);
      const priorAudit = await tx.get(auditRef);
      if (!snapshot.exists || snapshot.get("owner_id") !== ownerId) throw notFound();
      const contract = snapshot.data();
      const currentEndDate = contract.end_date && typeof contract.end_date.toDate === "function"
        ? businessDate(contract.end_date.toDate()) : null;
      if (priorAudit.exists && priorAudit.get("owner_id") === ownerId &&
          currentEndDate === request.endDate && contract.monthly_rent === request.monthlyRent &&
          (contract.note || "") === request.note) {
        return { contractId, idempotent: true };
      }
      if (contract.contract_status !== "ACTIVE" || contract.archived === true ||
          !(contract.end_date && typeof contract.end_date.toDate === "function") ||
          contract.end_date.toDate() <= new Date()) {
        throw conflict("CONTRACT_NOT_EDITABLE", "Chỉ có thể chỉnh sửa hợp đồng đang hiệu lực.");
      }
      if (currentEndDate !== request.expectedEndDate ||
          contract.monthly_rent !== request.expectedMonthlyRent ||
          (contract.note || "") !== request.expectedNote) {
        throw conflict("CONTRACT_CHANGED", "Hợp đồng đã được thay đổi. Hãy tải lại rồi thử lại.");
      }
      if (![contract.owner_id, contract.property_id, contract.room_id, contract.tenant_id]
        .every((value) => typeof value === "string" && value.length > 0 && !value.includes("/"))) {
        throw conflict("CONTRACT_SCHEMA_INVALID", "Không thể xác minh liên kết của hợp đồng.");
      }
      const roomRef = this.db.collection("Rooms").doc(contract.room_id);
      const propertyRef = this.db.collection("Properties").doc(contract.property_id);
      const tenantRef = this.db.collection("Tenants").doc(contract.tenant_id);
      const lockRef = this.db.collection("ContractRoomLocks").doc(contract.room_id);
      const [roomSnapshot, propertySnapshot, tenantSnapshot, lockSnapshot] = await Promise.all([
        tx.get(roomRef), tx.get(propertyRef), tx.get(tenantRef), tx.get(lockRef),
      ]);
      const room = roomSnapshot.data();
      const property = propertySnapshot.data();
      const tenant = tenantSnapshot.data();
      const lock = lockSnapshot.data();
      if (!roomSnapshot.exists || !propertySnapshot.exists || !tenantSnapshot.exists || !lockSnapshot.exists ||
          property.owner_id !== ownerId || property.property_status === "INACTIVE" || property.archived_at != null ||
          room.property_id !== contract.property_id || room.room_status !== "OCCUPIED" || room.archived_at != null ||
          tenant.owner_id !== ownerId || tenant.tenant_id !== contract.tenant_id || tenant.profile_status === "ARCHIVED" ||
          lock.owner_id !== ownerId || lock.property_id !== contract.property_id ||
          lock.room_id !== contract.room_id || lock.contract_id !== contractId) {
        throw conflict("CONTRACT_LINKAGE_INVALID", "Không thể xác minh nhà, phòng, người thuê và khóa hợp đồng.");
      }
      const startDate = contract.start_date && typeof contract.start_date.toDate === "function"
        ? businessDate(contract.start_date.toDate()) : null;
      if (startDate && request.endDate < startDate) {
        throw conflict("CONTRACT_END_DATE_BEFORE_START", "Ngày kết thúc không được trước ngày bắt đầu.");
      }
      const before = {
        end_date: contract.end_date,
        monthly_rent: contract.monthly_rent,
        note: contract.note || "",
      };
      const after = {
        end_date: Timestamp.fromDate(businessDateTimestamp(request.endDate)),
        monthly_rent: request.monthlyRent,
        note: request.note,
      };
      const now = FieldValue.serverTimestamp();
      tx.update(ref, {
        end_date: after.end_date,
        monthly_rent: after.monthly_rent,
        note: after.note,
        updated_at: now,
      });
      tx.create(auditRef, {
        event_type: "CONTRACT_TERMS_UPDATED",
        contract_id: contractId,
        owner_id: ownerId,
        actor_uid: actorUid,
        before,
        after,
        occurred_at: now,
      });
      return { contractId, idempotent: false };
    });
  }

  async deleteOrArchive({ contractId, ownerId, actorUid, reason }) {
    const contractRef = this.contractRef(contractId);
    const auditId = `contract-lifecycle-${createHash("sha256").update(`${ownerId}:${contractId}`).digest("hex")}`;
    const auditRef = this.db.collection("DataLifecycleAudits").doc(auditId);
    return this.db.runTransaction(async (tx) => {
      const snapshot = await tx.get(contractRef);
      if (ownerId !== actorUid) throw notFound();
      if (!snapshot.exists) {
        const priorAudit = await tx.get(auditRef);
        if (priorAudit.exists && priorAudit.get("owner_id") === ownerId && priorAudit.get("target_id") === contractId &&
            ["CONTRACT_DELETED", "CONTRACT_ARCHIVED"].includes(priorAudit.get("event_type"))) {
          return { action: priorAudit.get("event_type") === "CONTRACT_ARCHIVED" ? "ARCHIVED" : "DELETED", contractId, idempotent: true };
        }
        throw notFound();
      }
      if (snapshot.get("owner_id") !== ownerId) throw notFound();
      const contract = snapshot.data();
      if (contract.archived === true) return { action: "ARCHIVED", contractId, idempotent: true };
      const existingAudit = await tx.get(auditRef);
      if (existingAudit.exists) throw conflict("CONTRACT_AUDIT_CONFLICT", "Đã tồn tại dấu vết xóa hợp đồng; cần đối soát trước khi tiếp tục.");
      const refs = this._refs(contractId, contract);
      const [room, lock, summary, invoices, roomInvoices, tenantInvoices, payments, roomPayments, tenantPayments, details, maintenance, roomMaintenance, tenantMaintenance, notices, tenantNotices, invitations, tenantInvitations, tenantContracts] = await Promise.all([
        tx.get(refs.room), tx.get(refs.lock), tx.get(refs.summary),
        tx.get(this.db.collection("Invoices").where("contract_id", "==", contractId)),
        tx.get(this.db.collection("Invoices").where("room_id", "==", contract.room_id)),
        tx.get(this.db.collection("Invoices").where("tenant_id", "==", contract.tenant_id)),
        tx.get(this.db.collection("PaymentTransactions").where("contract_id", "==", contractId)),
        tx.get(this.db.collection("PaymentTransactions").where("room_id", "==", contract.room_id)),
        tx.get(this.db.collection("PaymentTransactions").where("tenant_id", "==", contract.tenant_id)),
        tx.get(this.db.collection("InvoiceDetails").where("contract_id", "==", contractId)),
        tx.get(this.db.collection("MaintenanceRequests").where("contract_id", "==", contractId)),
        tx.get(this.db.collection("MaintenanceRequests").where("room_id", "==", contract.room_id)),
        tx.get(this.db.collection("MaintenanceRequests").where("tenant_id", "==", contract.tenant_id)),
        tx.get(this.db.collection("Notifications").where("contract_id", "==", contractId)),
        tx.get(this.db.collection("Notifications").where("tenant_id", "==", contract.tenant_id)),
        tx.get(this.db.collection("TenantLinkInvitations").where("contract_id", "==", contractId)),
        tx.get(this.db.collection("TenantLinkInvitations").where("tenant_id", "==", contract.tenant_id)),
        tx.get(this.db.collection("Contracts").where("tenant_id", "==", contract.tenant_id)),
      ]);
      const decision = deletionDecision({ contractId, contract, room, lock, summary, invoices: mergeSnapshots(invoices, roomInvoices, tenantInvoices), payments: mergeSnapshots(payments, roomPayments, tenantPayments), details, maintenance: mergeSnapshots(maintenance, roomMaintenance, tenantMaintenance), notices: mergeSnapshots(notices, tenantNotices), invitations: mergeSnapshots(invitations, tenantInvitations), });
      if (decision.blockers.length) throw conflict("CONTRACT_DELETE_BLOCKED", decision.blockers[0], decision.blockers);
      const anotherActiveContract = tenantContracts.docs.some((item) => item.id !== contractId &&
        item.get("owner_id") === ownerId && item.get("contract_status") === "ACTIVE" &&
        item.get("end_date") && typeof item.get("end_date").toDate === "function" &&
        item.get("end_date").toDate() > new Date());
      const relatedOpenInvitations = [...new Map(mergeSnapshots(invitations, tenantInvitations).docs
        .filter((item) => item.get("owner_id") === ownerId &&
          (item.get("contract_id") === contractId ||
            (item.get("contract_id") == null && !anotherActiveContract)))
        .filter((item) => ["PENDING", "CLAIMED"].includes(item.get("status")))
        .map((item) => [item.ref.path, item])).values()];
      const pendingRequests = await Promise.all(relatedOpenInvitations.map((item) =>
        tx.get(item.ref.collection("requests").where("status", "==", "PENDING"))));
      const serverNow = FieldValue.serverTimestamp();
      const exactLock = lock.exists && lock.get("contract_id") === contractId;
      if (decision.action === "ARCHIVED") {
        tx.update(contractRef, {
          archived: true, archived_at: serverNow, archived_by: actorUid,
          archive_reason: reason, updated_at: serverNow,
          ...(contract.contract_status === "ACTIVE" ? { contract_status: "EXPIRED" } : {}),
        });
        if (exactLock) {
          if (room.exists && room.get("property_id") === contract.property_id && room.get("room_status") === "OCCUPIED") {
            tx.update(refs.room, { room_status: "AVAILABLE", updated_at: serverNow });
          }
          tx.update(refs.lock, { contract_id: null, updated_at: serverNow });
        }
        relatedOpenInvitations.forEach((item, index) => {
          tx.update(item.ref, {
            status: "CANCELLED", cancelled_at: serverNow,
            cancelled_reason: "CONTRACT_ARCHIVED", cancellation_reason_text: reason,
          });
          for (const requestSnapshot of pendingRequests[index].docs) {
            tx.update(requestSnapshot.ref, {
              status: "CANCELLED", cancelled_at: serverNow,
              cancellation_reason: "CONTRACT_ARCHIVED",
            });
          }
        });
        tx.create(auditRef, {
          event_type: "CONTRACT_ARCHIVED", target_id: contractId, owner_id: ownerId,
          actor_uid: actorUid, reason, occurred_at: serverNow,
        });
        return { action: "ARCHIVED", contractId, auditId: auditRef.id };
      }
      if (exactLock) {
        if (room.exists && room.get("property_id") === contract.property_id && room.get("room_status") === "OCCUPIED") {
          tx.update(refs.room, { room_status: "AVAILABLE", updated_at: serverNow });
        }
        tx.delete(refs.lock);
      }
      if (summary.exists) tx.delete(refs.summary);
      tx.delete(contractRef);
      tx.create(auditRef, {
        event_type: "CONTRACT_DELETED", target_id: contractId, owner_id: ownerId,
        actor_uid: actorUid, reason, occurred_at: serverNow,
      });
      return { action: "DELETED", contractId, auditId: auditRef.id };
    });
  }

  async terminate({ contractId, ownerId, actorUid, request, requestHash }) {
    const contractRef = this.contractRef(contractId);
    const initial = await contractRef.get();
    if (!initial.exists) throw notFound();
    if (initial.get("owner_id") !== ownerId || ownerId !== actorUid) {
      throw notFound();
    }

    const contract = initial.data();
    const refs = this._refs(contractId, contract);
    const notificationId = `${contractId}_CONTRACT_TERMINATED`;
    const notificationRef = this.db.collection("Notifications").doc(notificationId);
    const invoiceQuery = this.db.collection("Invoices")
      .where("contract_id", "==", contractId);
    const paymentQuery = this.db.collection("PaymentTransactions")
      .where("contract_id", "==", contractId);
    const deletionAuditQuery = this.db.collection("InvoiceDeletionAudits")
      .where("contract_id", "==", contractId);
    const invitationQuery = this.db.collection("TenantLinkInvitations")
      .where("contract_id", "==", contractId);
    const tenantInvitationQuery = this.db.collection("TenantLinkInvitations")
      .where("tenant_id", "==", contract.tenant_id);
    const tenantContractsQuery = this.db.collection("Contracts")
      .where("tenant_id", "==", contract.tenant_id);

    return this.db.runTransaction(async (tx) => {
      const currentSnapshot = await tx.get(contractRef);
      if (!currentSnapshot.exists) throw notFound();
      const current = currentSnapshot.data();
      if (current.owner_id !== ownerId || ownerId !== actorUid) throw notFound();
      if (current.contract_status === "ENDED") {
        // A timed-out caller can safely retry: the first transaction already
        // committed all of its writes. Do not apply a second settlement.
        if (current.termination_request_hash !== requestHash) {
          throw conflict("CONTRACT_ALREADY_TERMINATED", "Hợp đồng đã được thanh lý bởi một yêu cầu khác.");
        }
        return { alreadyTerminated: true, contractId };
      }
      if (current.contract_status !== "ACTIVE") {
        throw conflict("CONTRACT_NOT_ACTIVE", "Hợp đồng không còn hiệu lực.");
      }

      const currentRefs = this._refs(contractId, current);
      if (current.room_id !== contract.room_id || current.property_id !== contract.property_id ||
          current.tenant_id !== contract.tenant_id) {
        throw conflict("CONTRACT_CHANGED", "Thông tin hợp đồng đã thay đổi. Hãy tải lại.");
      }
      const startValue = current.move_in_date || current.start_date;
      const startDate = startValue && typeof startValue.toDate === "function"
        ? businessDate(startValue.toDate()) : null;
      if (!startDate || request.moveOutDate < startDate) {
        throw conflict("MOVE_OUT_BEFORE_START", "Ngày dọn đi không được trước ngày nhận phòng.");
      }

      const [property, room, lock, tenant, summary, notification, invoices, payments, deletionAudits, invitations, tenantInvitations, tenantContracts] =
        await Promise.all([
          tx.get(currentRefs.property), tx.get(currentRefs.room),
          tx.get(currentRefs.lock), tx.get(currentRefs.tenant),
          tx.get(currentRefs.summary), tx.get(notificationRef),
          tx.get(invoiceQuery), tx.get(paymentQuery), tx.get(deletionAuditQuery), tx.get(invitationQuery),
          tx.get(tenantInvitationQuery), tx.get(tenantContractsQuery),
        ]);
      const state = this._validateBillingState({
        contractId, contract: current, property, room, lock, summary,
        invoices: invoices.docs, payments: payments.docs,
        deletionAudits: deletionAudits.docs,
        tenant: tenant.data(),
      });
      if (!state.canTerminate) {
        throw conflict("TERMINATION_BLOCKED", state.blockers[0].message, state.blockers);
      }
      if (notification.exists) {
        throw conflict("NOTIFICATION_EXISTS", "Thông báo thanh lý đã tồn tại; cần kiểm tra dữ liệu.");
      }
      if (request.finalInvoiceId) {
        const finalInvoice = state.invoices.find((item) => item.id === request.finalInvoiceId);
        if (!finalInvoice || finalInvoice.type !== "FINAL_SETTLEMENT" ||
            finalInvoice.finalSettlementContractId !== contractId ||
            finalInvoice.status !== "PAID" || finalInvoice.remainingAmount !== 0) {
          throw conflict("FINAL_INVOICE_NOT_PAID", "Hóa đơn tất toán chưa được thanh toán đủ.");
        }
      }

      // Invalidate all unused codes scoped to this exact contract in the same
      // transaction. Keep request documents as auditable cancelled history.
      const anotherActiveContract = tenantContracts.docs.some((item) => item.id !== contractId &&
        item.get("owner_id") === ownerId && item.get("contract_status") === "ACTIVE" &&
        item.get("end_date") && typeof item.get("end_date").toDate === "function" &&
        item.get("end_date").toDate() > new Date());
      const openInvitations = [...new Map([...invitations.docs, ...tenantInvitations.docs]
        .filter((item) => ["PENDING", "CLAIMED"].includes(item.get("status")))
        .filter((item) => item.get("owner_id") === ownerId &&
          (item.get("contract_id") === contractId ||
            (item.get("contract_id") == null && !anotherActiveContract)))
        .map((item) => [item.ref.path, item])).values()];
      const invitationRequests = await Promise.all(openInvitations.map((item) =>
        tx.get(item.ref.collection("requests").where("status", "==", "PENDING"))));

      // Hash is retained in the service for audit/debugging parity, but the
      // operation is naturally idempotent by contract state and deterministic
      // notification ID; no caller-supplied identity is stored as authority.
      void requestHash;
      const { FieldValue, Timestamp } = require("firebase-admin/firestore");
      const serverNow = FieldValue.serverTimestamp();
      const moveOut = Timestamp.fromDate(new Date(`${request.moveOutDate}T00:00:00.000Z`));
      const refund = request.depositReceivedAmount - request.depositDeductionAmount;

      tx.update(contractRef, {
        contract_status: "ENDED",
        move_out_date: moveOut,
        termination_reason: request.reason,
        termination_note: request.note,
        terminated_at: serverNow,
        terminated_by: actorUid,
        termination_request_hash: requestHash,
        deposit_settlement: {
          deposit_received_amount: request.depositReceivedAmount,
          deduction_amount: request.depositDeductionAmount,
          deduction_reason: request.depositDeductionReason,
          refund_amount: refund,
          refund_confirmed: request.depositRefundConfirmed,
          settlement_note: request.settlementNote,
          final_invoice_decision: request.finalInvoiceDecision,
          final_invoice_id: request.finalInvoiceId,
          confirmed_by: actorUid,
          confirmed_at: serverNow,
        },
        updated_at: serverNow,
      });
      tx.update(currentRefs.summary, {
        updated_at: serverNow,
        last_operation_type: "CONTRACT_TERMINATED",
        last_operation_id: contractId,
        last_invoice_id: "",
      });
      tx.update(currentRefs.room, { room_status: "AVAILABLE", updated_at: serverNow });
      tx.update(currentRefs.lock, { contract_id: null, updated_at: serverNow });
      openInvitations.forEach((item, index) => {
        tx.update(item.ref, { status: "CANCELLED", cancelled_at: serverNow, cancelled_reason: "CONTRACT_ENDED" });
        for (const requestSnapshot of invitationRequests[index].docs) {
          tx.update(requestSnapshot.ref, { status: "CANCELLED", cancelled_at: serverNow, cancellation_reason: "CONTRACT_ENDED" });
        }
      });
      const tenantData = tenant.data();
      if (tenantData?.owner_id === ownerId && tenantData.link_status === "LINKED" &&
          typeof tenantData.user_id === "string" && tenantData.user_id.length > 0) {
        tx.create(notificationRef, {
          notification_id: notificationId,
          notification_type: "CONTRACT_TERMINATED",
          recipient_user_id: tenantData.user_id,
          recipient_role: "TENANT",
          owner_id: ownerId,
          tenant_id: current.tenant_id,
          contract_id: contractId,
          title: "Hợp đồng đã thanh lý",
          body: "Chủ nhà đã xác nhận thanh lý hợp đồng thuê của bạn.",
          is_read: false,
          read_at: null,
          created_at: serverNow,
        });
      }
      return { alreadyTerminated: false, contractId, roomId: current.room_id };
    });
  }

  async _loadRelated(contractSnapshot) {
    const contract = contractSnapshot.data();
    const refs = this._refs(contractSnapshot.id, contract);
    const invoiceQuery = this.db.collection("Invoices")
      .where("contract_id", "==", contractSnapshot.id);
    const paymentQuery = this.db.collection("PaymentTransactions")
      .where("contract_id", "==", contractSnapshot.id);
    const deletionAuditQuery = this.db.collection("InvoiceDeletionAudits")
      .where("contract_id", "==", contractSnapshot.id);
    const [property, room, lock, tenant, summary, invoices, payments, deletionAudits] = await Promise.all([
      refs.property.get(), refs.room.get(), refs.lock.get(), refs.tenant.get(),
      refs.summary.get(), invoiceQuery.get(), paymentQuery.get(), deletionAuditQuery.get(),
    ]);
    return this._validateBillingState({
      contractId: contractSnapshot.id, contract, property, room, lock, summary,
      invoices: invoices.docs, payments: payments.docs,
      deletionAudits: deletionAudits.docs,
      tenant: tenant.data(),
    });
  }

  _refs(contractId, contract) {
    if (![contract.owner_id, contract.property_id, contract.room_id, contract.tenant_id]
      .every((value) => typeof value === "string" && value.length > 0 && !value.includes("/"))) {
      throw conflict("CONTRACT_SCHEMA_INVALID", "Dữ liệu liên kết của hợp đồng không hợp lệ.");
    }
    return {
      property: this.db.collection("Properties").doc(contract.property_id),
      room: this.db.collection("Rooms").doc(contract.room_id),
      lock: this.db.collection("ContractRoomLocks").doc(contract.room_id),
      tenant: this.db.collection("Tenants").doc(contract.tenant_id),
      summary: this.db.collection("ContractBillingSummaries").doc(contractId),
    };
  }

  _validateBillingState({ contractId, contract, property, room, lock, summary, invoices, payments, deletionAudits = [], tenant }) {
    const blockers = [];
    const ownerId = contract.owner_id;
    if (!property.exists || property.get("owner_id") !== ownerId ||
        !room.exists || room.get("property_id") !== contract.property_id ||
        room.get("room_status") !== "OCCUPIED" || !lock.exists ||
        lock.get("owner_id") !== ownerId || lock.get("property_id") !== contract.property_id ||
        lock.get("room_id") !== contract.room_id || lock.get("contract_id") !== contractId) {
      blockers.push({ code: "ROOM_OR_LOCK_INCONSISTENT", message: "Phòng hoặc khóa phòng không còn khớp hợp đồng." });
    }
    if (!tenant || tenant.owner_id !== ownerId || tenant.tenant_id !== contract.tenant_id) {
      blockers.push({ code: "TENANT_INCONSISTENT", message: "Không xác minh được hồ sơ người thuê của hợp đồng." });
    }

    const summaryData = summary.exists ? summary.data() : null;
    if (!summaryData || summaryData.contract_id !== contractId || summaryData.owner_id !== ownerId ||
        summaryData.initialized !== true || summaryData.schema_version !== 2 ||
        !Number.isSafeInteger(summaryData.unpaid_invoice_count) || summaryData.unpaid_invoice_count < 0) {
      blockers.push({ code: "BILLING_SUMMARY_NOT_READY", message: "Sổ tổng hợp hóa đơn chưa được xác minh hoặc migration chưa hoàn tất." });
    }

    const paymentTotals = new Map();
    const paymentRows = [];
    const invoiceMap = new Map();
    const auditById = new Map(deletionAudits.map((doc) => [doc.id, doc.data()]));
    for (const doc of payments) {
      const payment = doc.data();
      if (payment.transaction_id !== doc.id || payment.contract_id !== contractId ||
          payment.owner_id !== ownerId || typeof payment.invoice_id !== "string" ||
          !Number.isSafeInteger(payment.amount) || payment.amount <= 0 ||
          payment.transaction_status !== "SUCCESS" || payment.payment_method !== "CASH" ||
          typeof payment.confirmed_by !== "string" || !payment.confirmed_by) {
        blockers.push({ code: "PAYMENT_DATA_INVALID", message: "Có giao dịch thanh toán không hợp lệ; cần kiểm tra thủ công." });
        continue;
      }
      paymentRows.push(payment);
      paymentTotals.set(payment.invoice_id, (paymentTotals.get(payment.invoice_id) || 0) + payment.amount);
    }

    let unpaidCount = 0;
    const invoiceItems = [];
    for (const doc of invoices) {
      const item = doc.data();
      if (item.invoice_id !== doc.id || item.contract_id !== contractId || item.owner_id !== ownerId ||
          item.room_id !== contract.room_id || item.tenant_id !== contract.tenant_id ||
          item.property_id !== contract.property_id) {
        blockers.push({ code: "INVOICE_RELATION_INVALID", message: "Có hóa đơn không khớp hợp đồng, phòng hoặc người thuê." });
        continue;
      }
      if (item.invoice_status === "DRAFT") {
        blockers.push({ code: "DRAFT_INVOICE_EXISTS", message: "Có hóa đơn nháp chưa hoàn tất. Hãy hoàn tất hoặc xử lý hóa đơn nháp trước." });
        continue;
      }
      const total = item.total_amount;
      const paid = item.paid_amount ?? 0;
      const remaining = item.remaining_amount ?? (Number.isSafeInteger(total) && Number.isSafeInteger(paid) ? total - paid : null);
      if (item.invoice_status === "CANCELLED") {
        const audit = typeof item.deletion_id === "string" ? auditById.get(item.deletion_id) : null;
        const auditedPayments = Array.isArray(audit?.payment_snapshots) ? audit.payment_snapshots : [];
        const auditedPaid = auditedPayments.reduce((sum, payment) => sum + payment.amount, 0);
        const retainedPayments = paymentRows.filter((payment) => payment.invoice_id === doc.id);
        const auditedPaymentById = new Map(auditedPayments.map((payment) => [payment.transaction_id, payment]));
        const actualPaymentsMatchAudit = retainedPayments.length === auditedPayments.length &&
          retainedPayments.every((payment) => {
            const audited = auditedPaymentById.get(payment.transaction_id);
            return audited && audited.invoice_id === payment.invoice_id &&
              audited.contract_id === payment.contract_id && audited.owner_id === payment.owner_id &&
              audited.amount === payment.amount && audited.payment_method === payment.payment_method &&
              audited.transaction_status === payment.transaction_status &&
              audited.confirmed_by === payment.confirmed_by;
          });
        if (!audit || audit.deletion_type !== "CANCELLED_WITH_PAYMENTS" ||
            audit.invoice_id !== doc.id || audit.owner_id !== ownerId || audit.contract_id !== contractId ||
            audit.refund_issued !== false || !Number.isSafeInteger(total) || total <= 0 ||
            !Number.isSafeInteger(paid) || !Number.isSafeInteger(remaining) || paid <= 0 ||
            paid + remaining !== total || auditedPaid !== paid || !actualPaymentsMatchAudit ||
            audit.invoice_snapshot?.total_amount !== total ||
            audit.invoice_snapshot?.paid_amount !== paid ||
            audit.invoice_snapshot?.remaining_amount !== remaining) {
          blockers.push({ code: "CANCELLED_INVOICE_AUDIT_INVALID", message: "Hóa đơn đã hủy hoặc lịch sử thanh toán chưa được xác minh." });
          continue;
        }
        invoiceMap.set(doc.id, {
          id: doc.id,
          period: typeof item.billing_period === "string" ? item.billing_period : "",
          type: item.invoice_type === "FINAL_SETTLEMENT" ? "FINAL_SETTLEMENT" : "REGULAR",
          finalSettlementContractId: item.final_settlement_contract_id || null,
          status: "CANCELLED", totalAmount: total, paidAmount: paid,
          remainingAmount: remaining, cancelled: true,
        });
        continue;
      }
      if (!Number.isSafeInteger(total) || !Number.isSafeInteger(paid) || !Number.isSafeInteger(remaining) ||
          total < 0 || paid < 0 || remaining < 0 || paid + remaining !== total ||
          (remaining > 0 && !["UNPAID", "PARTIALLY_PAID"].includes(item.invoice_status)) ||
          (remaining === 0 && item.invoice_status !== "PAID")) {
        blockers.push({ code: "INVOICE_BALANCE_INVALID", message: "Số dư hoặc trạng thái của một hóa đơn không hợp lệ." });
        continue;
      }
      if ((paymentTotals.get(doc.id) || 0) !== paid) {
        blockers.push({ code: "PAYMENT_SUM_MISMATCH", message: "Tổng giao dịch thanh toán không khớp số tiền đã trả của hóa đơn." });
      }
      if (remaining > 0) unpaidCount++;
      const parsed = {
        id: doc.id,
        period: typeof item.billing_period === "string" ? item.billing_period : "",
        type: item.invoice_type === "FINAL_SETTLEMENT" ? "FINAL_SETTLEMENT" : "REGULAR",
        finalSettlementContractId: item.final_settlement_contract_id || null,
        status: item.invoice_status,
        totalAmount: total,
        paidAmount: paid,
        remainingAmount: remaining,
      };
      invoiceItems.push(parsed);
      invoiceMap.set(doc.id, parsed);
    }
    for (const invoiceId of paymentTotals.keys()) {
      if (!invoiceMap.has(invoiceId)) blockers.push({ code: "ORPHAN_PAYMENT", message: "Có giao dịch thanh toán không liên kết được với hóa đơn." });
    }
    for (const payment of paymentRows) {
      const invoice = invoiceMap.get(payment.invoice_id);
      if (invoice && (payment.tenant_id !== contract.tenant_id ||
          payment.room_id !== contract.room_id || payment.property_id !== contract.property_id ||
          (typeof payment.billing_period === "string" && payment.billing_period !== invoice.period))) {
        blockers.push({ code: "PAYMENT_RELATION_INVALID", message: "Thông tin liên kết của một giao dịch thanh toán không khớp hóa đơn." });
      }
    }
    if (summaryData && summaryData.unpaid_invoice_count !== unpaidCount) {
      blockers.push({ code: "SUMMARY_MISMATCH", message: "Sổ tổng hợp không khớp các hóa đơn hiện có; cần đối soát trước khi thanh lý." });
    }
    if (unpaidCount > 0) blockers.push({ code: "UNPAID_INVOICES", message: `Còn ${unpaidCount} hóa đơn chưa thanh toán đủ.` });
    if (contract.contract_status !== "ACTIVE") blockers.push({ code: "CONTRACT_NOT_ACTIVE", message: "Hợp đồng không còn hiệu lực." });

    return {
      canTerminate: blockers.length === 0,
      blockers,
      contract: {
        id: contractId,
        ownerId,
        propertyId: contract.property_id,
        roomId: contract.room_id,
        tenantId: contract.tenant_id,
        status: contract.contract_status,
        startDate: asIso(contract.move_in_date || contract.start_date),
        endDate: asIso(contract.end_date),
        moveOutDate: asIso(contract.move_out_date),
        monthlyRent: contract.monthly_rent,
        depositAmount: contract.deposit_amount,
      },
      room: room.exists ? { id: contract.room_id, status: room.get("room_status") } : null,
      tenant: tenant ? { id: contract.tenant_id, name: tenant.full_name || "" } : null,
      summary: summaryData ? { initialized: summaryData.initialized, unpaidInvoiceCount: summaryData.unpaid_invoice_count } : null,
      invoices: invoiceItems,
    };
  }
}

function deletionDecision({ contractId, contract, room, lock, summary, invoices, payments, details, maintenance, notices, invitations }) {
  const now = new Date();
  const endDate = contract.end_date && typeof contract.end_date.toDate === "function"
    ? contract.end_date.toDate() : contract.end_date instanceof Date ? contract.end_date : null;
  const expired = endDate instanceof Date && Number.isFinite(endDate.getTime()) && endDate <= now;
  const terminal = ["ENDED", "EXPIRED", "CANCELLED", "TERMINATED"].includes(contract.contract_status) || expired;
  const blockers = [];
  if (!terminal) blockers.push("Chỉ có thể xóa hoặc lưu trữ hợp đồng đã kết thúc, hết hạn hoặc bị hủy.");
  if (!room.exists || room.get("property_id") !== contract.property_id) blockers.push("Không xác minh được phòng thuộc nhà trọ của hợp đồng.");
  const relatedInvoices = invoices.docs.filter((doc) => {
    if (doc.get("contract_id") === contractId) return true;
    if (doc.get("contract_id") != null || doc.get("tenant_id") !== contract.tenant_id) return false;
    const invoiceOwner = doc.get("owner_id");
    const invoiceRoom = doc.get("room_id");
    return (invoiceOwner == null || invoiceOwner === contract.owner_id) &&
      (invoiceRoom == null || invoiceRoom === contract.room_id);
  });
  const unpaid = relatedInvoices.filter((item) => {
    const data = item.data();
    const remaining = data.remaining_amount;
    return data.invoice_status === "DRAFT" || (Number.isSafeInteger(remaining)
      ? remaining > 0
      : !["PAID", "CANCELLED", "VOID"].includes(data.invoice_status));
  });
  if (unpaid.length) blockers.push(`Còn ${unpaid.length} hóa đơn chưa thanh toán hoặc chưa thể xác minh.`);
  const settlement = contract.deposit_settlement;
  const deposit = Number.isSafeInteger(contract.deposit_amount) ? contract.deposit_amount : null;
  if (deposit === null || deposit < 0) blockers.push("Tiền cọc trong hợp đồng không hợp lệ.");
  else if (deposit > 0) {
    const received = settlement?.deposit_received_amount;
    const deduction = settlement?.deduction_amount;
    const refund = settlement?.refund_amount;
    const settlementValid = Number.isSafeInteger(received) && received >= 0 && received <= deposit &&
      Number.isSafeInteger(deduction) && deduction >= 0 && deduction <= received &&
      Number.isSafeInteger(refund) && refund === received - deduction &&
      (deduction === 0 || (typeof settlement.deduction_reason === "string" && settlement.deduction_reason.trim().length >= 2)) &&
      (refund === 0 || settlement.refund_confirmed === true);
    if (!settlementValid) blockers.push("Tiền cọc chưa được quyết toán đầy đủ hoặc số liệu quyết toán không khớp.");
  }
  if (summary.exists && (summary.get("initialized") !== true || summary.get("unpaid_invoice_count") !== 0)) {
    blockers.push("Sổ tổng hợp hóa đơn chưa khớp; cần đối soát trước khi xóa hợp đồng.");
  }
  const relatedInvoiceIds = new Set(relatedInvoices.map((doc) => doc.id));
  const relatedPayments = payments.docs.filter((doc) => doc.get("contract_id") === contractId ||
    (doc.get("contract_id") == null && doc.get("tenant_id") === contract.tenant_id &&
      (doc.get("owner_id") == null || doc.get("owner_id") === contract.owner_id) &&
      (doc.get("room_id") === contract.room_id || relatedInvoiceIds.has(doc.get("invoice_id")) || !doc.get("room_id"))));
  const relatedInvitations = invitations.docs.filter((doc) => doc.get("contract_id") === contractId ||
    (doc.get("contract_id") == null && doc.get("tenant_id") === contract.tenant_id));
  const relatedMaintenance = maintenance.docs.filter((doc) => doc.get("contract_id") === contractId ||
    (doc.get("contract_id") == null && doc.get("tenant_id") === contract.tenant_id &&
      (doc.get("room_id") === contract.room_id || !doc.get("room_id"))));
  const relatedNotices = notices.docs.filter((doc) => doc.get("contract_id") === contractId ||
    (doc.get("contract_id") == null && doc.get("tenant_id") === contract.tenant_id && doc.get("owner_id") === contract.owner_id));
  const hasHistory = relatedInvoices.length > 0 || relatedPayments.length > 0 || details.size > 0 ||
    relatedMaintenance.length > 0 || relatedNotices.length > 0 || relatedInvitations.length > 0;
  return {
    canDelete: blockers.length === 0,
    blockers,
    action: hasHistory ? "ARCHIVED" : "DELETED",
    hasHistory,
    contract: {
      id: contractId, status: expired && contract.contract_status === "ACTIVE" ? "EXPIRED" : contract.contract_status,
      roomId: contract.room_id, tenantId: contract.tenant_id,
      endDate: asIso(contract.end_date), moveOutDate: asIso(contract.move_out_date),
      terminationReason: contract.termination_reason || contract.cancellation_reason || "",
    },
  };
}

function mergeSnapshots(...snapshots) {
  const docs = new Map();
  for (const snapshot of snapshots) for (const item of snapshot.docs) docs.set(item.ref.path, item);
  const values = [...docs.values()];
  return { docs: values, size: values.length };
}

function asIso(value) {
  return value && typeof value.toDate === "function" ? value.toDate().toISOString() : null;
}
function notFound() {
  const error = new Error("Không tìm thấy hợp đồng.");
  error.code = "CONTRACT_NOT_FOUND";
  error.status = 404;
  return error;
}
function conflict(code, message, blockers) {
  const error = new Error(message);
  error.code = code;
  error.status = 409;
  if (blockers) error.blockers = blockers;
  return error;
}

module.exports = { ContractRepository };
