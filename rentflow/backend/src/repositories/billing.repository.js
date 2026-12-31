const { createHash } = require("node:crypto");
const { FieldValue, Timestamp } = require("firebase-admin/firestore");

class BillingRepository {
  constructor(db, { summariesEnabled = false } = {}) {
    this.db = db;
    this.summariesEnabled = summariesEnabled;
  }

  /**
   * Issues an invoice through one Admin transaction. The request contains the
   * proposed snapshots calculated by Flutter, but every financial value and
   * every source relation is checked again against authoritative documents.
   */
  async issueInvoice({ ownerId, actorUid, role, invoiceId, proposed, lines }) {
    const db = this.db;
    const invoiceRef = db.collection("Invoices").doc(invoiceId);
    const contractRef = db.collection("Contracts").doc(proposed.contractId);
    const roomRef = db.collection("Rooms").doc(proposed.roomId);
    const tenantRef = db.collection("Tenants").doc(proposed.tenantId);
    const propertyRef = db.collection("Properties").doc(proposed.propertyId);
    const summaryRef = db.collection("ContractBillingSummaries").doc(proposed.contractId);
    const ownerNoticeRef = db.collection("Notifications").doc(`${invoiceId}_OWNER`);
    const tenantNoticeRef = db.collection("Notifications").doc(`${invoiceId}_TENANT`);
    const priorRef = proposed.priorInvoiceId
      ? db.collection("Invoices").doc(proposed.priorInvoiceId) : null;
    const detailRefs = lines.map((line) => db.collection("InvoiceDetails").doc(line.id));
    const sourceRefs = [];
    for (const line of lines) {
      if (line.utilityReadingId) sourceRefs.push(db.collection("UtilityReadings").doc(line.utilityReadingId));
      if (line.utilityRateId) sourceRefs.push(db.collection("UtilityRates").doc(line.utilityRateId));
      if (line.serviceId) sourceRefs.push(db.collection("Services").doc(line.serviceId));
      if (line.appliedServiceId) sourceRefs.push(db.collection("AppliedServices").doc(line.appliedServiceId));
    }
    const uniqueSourceRefs = [...new Map(sourceRefs.map((ref) => [ref.path, ref])).values()];
    const ownerMappingRef = db.collection("AuthUidMappings").doc(ownerId);
    const managerAssignmentRef = role === "MANAGER"
      ? db.collection("ManagerAssignments").doc(actorUid) : null;
    const managerPropertyRef = role === "MANAGER"
      ? managerAssignmentRef.collection("properties").doc(proposed.propertyId) : null;
    const periodInvoicesQuery = db.collection("Invoices")
      .where("property_id", "==", proposed.propertyId)
      .where("room_id", "==", proposed.roomId)
      .where("billing_period", "==", proposed.billingPeriod);
    const requestFingerprint = createHash("sha256").update(stableJson({
      ownerId, actorUid, proposed, lines: lines.map((line) => line.raw),
    })).digest("hex");

    return db.runTransaction(async (tx) => {
      // All reads are completed before writes. The deterministic invoice ID
      // serializes retries and competing issue requests for the same invoice.
      const [contractSnap, roomSnap, tenantSnap, propertySnap, invoiceSnap,
        summarySnap, ownerNoticeSnap, tenantNoticeSnap, priorSnap,
        detailSnaps, sourceSnaps, ownerMappingSnap, periodInvoicesSnap,
        managerAssignmentSnap, managerPropertySnap] = await Promise.all([
        tx.get(contractRef), tx.get(roomRef), tx.get(tenantRef), tx.get(propertyRef),
        tx.get(invoiceRef), tx.get(summaryRef), tx.get(ownerNoticeRef),
        tx.get(tenantNoticeRef), priorRef ? tx.get(priorRef) : Promise.resolve(null),
        Promise.all(detailRefs.map((ref) => tx.get(ref))),
        Promise.all(uniqueSourceRefs.map((ref) => tx.get(ref))), tx.get(ownerMappingRef),
        tx.get(periodInvoicesQuery),
        managerAssignmentRef ? tx.get(managerAssignmentRef) : Promise.resolve(null),
        managerPropertyRef ? tx.get(managerPropertyRef) : Promise.resolve(null),
      ]);
      const ownerUserId = ownerMappingSnap.data()?.user_document_id;
      const ownerUserRef = typeof ownerUserId === "string"
        ? db.collection("Users").doc(ownerUserId) : null;
      const ownerUserSnap = ownerUserRef ? await tx.get(ownerUserRef) : null;
      const tenant = tenantSnap.data();
      const linkedTenantUserId = tenant?.link_status === "LINKED"
        ? tenant.user_id : null;
      // Older valid Tenant profiles predate link_status. A missing account ID
      // is sufficient evidence that the renter has no RentFlow login; an
      // explicit LINKED state without a verifiable identity remains invalid.
      const unlinkedTenantProfile = tenant?.user_id == null &&
        (tenant?.link_status == null || ["UNLINKED", "PENDING"].includes(tenant.link_status));
      const linkedTenantProfile = typeof linkedTenantUserId === "string" &&
        linkedTenantUserId.length > 0 && !linkedTenantUserId.includes("/");
      const tenantUserId = linkedTenantProfile ? linkedTenantUserId : null;
      const tenantUserRef = tenantUserId ? db.collection("Users").doc(tenantUserId) : null;
      const tenantUserSnap = tenantUserRef ? await tx.get(tenantUserRef) : null;
      const tenantFirebaseUid = tenantUserSnap?.data()?.firebase_uid;
      const tenantMappingRef = typeof tenantFirebaseUid === "string"
        ? db.collection("AuthUidMappings").doc(tenantFirebaseUid) : null;
      const tenantMappingSnap = tenantMappingRef ? await tx.get(tenantMappingRef) : null;
      const contract = contractSnap.data();
      const room = roomSnap.data();
      const property = propertySnap.data();
      const summary = summarySnap.data();
      const linkedIdentityValid = linkedTenantProfile && tenantUserSnap?.exists === true &&
        tenantUserSnap.data()?.role === "TENANT" &&
        tenantUserSnap.data()?.account_status === "ACTIVE" &&
        tenantUserSnap.data()?.user_id != null &&
        tenantUserSnap.data()?.firebase_uid === tenantFirebaseUid &&
        tenantMappingSnap?.exists === true &&
        tenantMappingSnap.data()?.user_document_id === tenantUserId &&
        tenantMappingSnap.data()?.user_id === tenantUserSnap.data()?.user_id;
      const tenantIdentityValid = unlinkedTenantProfile || linkedIdentityValid;
      if (!contractSnap.exists || !roomSnap.exists || !tenantSnap.exists || !propertySnap.exists ||
          contract?.owner_id !== ownerId || property?.owner_id !== ownerId ||
          contract?.property_id !== proposed.propertyId || room?.property_id !== proposed.propertyId ||
          contract?.room_id !== proposed.roomId || contract?.tenant_id !== proposed.tenantId ||
          contract?.representative_tenant_id !== proposed.tenantId ||
          tenant?.owner_id !== ownerId || tenant?.tenant_id !== proposed.tenantId ||
          !tenantIdentityValid ||
          contract?.monthly_rent !== proposed.monthlyRent || !ownerMappingSnap.exists ||
          !ownerUserSnap?.exists || ownerUserSnap.data()?.firebase_uid !== ownerId ||
          ownerUserSnap.data()?.user_id !== ownerMappingSnap.data()?.user_id ||
          ownerUserSnap.data()?.role !== "OWNER" || ownerUserSnap.data()?.account_status !== "ACTIVE") {
        throw conflict("INVOICE_SOURCE_CHANGED", "Hợp đồng, phòng hoặc hồ sơ thuê đã thay đổi; hãy tải lại.");
      }
      // Reveal eligibility only after proving that this source belongs to the
      // authenticated Owner. Otherwise an Owner could probe another Owner's
      // room status by submitting guessed document IDs.
      if (room?.room_status !== "OCCUPIED") {
        throw conflict("ROOM_NOT_OCCUPIED", "Phòng chưa có người thuê; không thể phát hành hóa đơn định kỳ.");
      }
      if (room?.archived_at != null) {
        throw conflict("ROOM_ARCHIVED", "Phòng đã được lưu trữ; không thể phát hành hóa đơn.");
      }
      if (property?.property_status === "INACTIVE" || property?.archived_at != null) {
        throw conflict("PROPERTY_INACTIVE", "Nhà trọ đã ngừng hoạt động hoặc được lưu trữ; không thể phát hành hóa đơn.");
      }
      if (contract?.contract_status !== "ACTIVE") {
        throw conflict("CONTRACT_NOT_ACTIVE", "Hợp đồng không còn hiệu lực để lập hóa đơn định kỳ.");
      }
      if (role === "MANAGER") {
        const assignment = managerAssignmentSnap?.data();
        const assignedProperty = managerPropertySnap?.data();
        if (!managerAssignmentSnap?.exists || !managerPropertySnap?.exists ||
            assignment?.firebase_uid !== actorUid || assignment?.owner_id !== ownerId ||
            assignment?.status !== "ACTIVE" || assignment?.account_status !== "ACTIVE" ||
            !Array.isArray(assignment?.property_ids) || !assignment.property_ids.includes(proposed.propertyId) ||
            !Array.isArray(assignment?.permissions) || !assignment.permissions.includes("bills") ||
            assignedProperty?.property_id !== proposed.propertyId || assignedProperty?.owner_id !== ownerId ||
            proposed.invoiceType === "FINAL_SETTLEMENT" || ownerId === actorUid) {
          throw forbidden("MANAGER_INVOICE_FORBIDDEN", "Manager không còn quyền lập hóa đơn cho nhà trọ này.");
        }
      }
      if (invoiceSnap.exists) {
        const existing = invoiceSnap.data();
        const storedTenantUserId = existing?.tenant_user_id ?? null;
        const tenantNoticeComplete = storedTenantUserId == null
          ? !tenantNoticeSnap.exists
          : typeof storedTenantUserId === "string" && tenantNoticeSnap.exists &&
            tenantNoticeSnap.data()?.recipient_user_id === storedTenantUserId;
        if (existing?.owner_id === ownerId && existing?.created_by === actorUid &&
            existing?.request_fingerprint === requestFingerprint && ownerNoticeSnap.exists &&
            tenantNoticeComplete && detailSnaps.length === lines.length &&
            detailSnaps.every((snap) => snap.exists) && summarySnap.exists) {
          return { invoiceId, totalAmount: existing.total_amount,
            status: existing.invoice_status, idempotent: true };
        }
        throw conflict("INVOICE_ALREADY_EXISTS", "Mã hóa đơn đã được sử dụng với dữ liệu khác.");
      }
      if (ownerNoticeSnap.exists || tenantNoticeSnap.exists || detailSnaps.some((snap) => snap.exists)) {
        throw conflict("INVOICE_ALREADY_EXISTS", "Hóa đơn hoặc dữ liệu của lần phát hành trước đã tồn tại.");
      }
      if (!this.summariesEnabled || !summarySnap.exists || summary?.initialized !== true ||
          summary?.schema_version !== 2 || summary?.owner_id !== ownerId ||
          summary?.contract_id !== proposed.contractId || !Number.isSafeInteger(summary?.unpaid_invoice_count) ||
          summary.unpaid_invoice_count < 0) {
        throw conflict("BILLING_SUMMARY_INVALID", "Sổ hóa đơn chưa sẵn sàng; chưa phát hành hóa đơn.");
      }
      const migrationLock = await tx.get(db.collection("ContractBillingMigrationLocks").doc(proposed.contractId));
      if (migrationLock.exists) throw conflict("BILLING_MIGRATION_LOCKED", "Hóa đơn đang tạm khóa trong quá trình đối soát.");
      if (priorRef && (!priorSnap?.exists || priorSnap.data()?.contract_id !== proposed.contractId ||
          priorSnap.data()?.owner_id !== ownerId || priorSnap.data()?.invoice_type === "FINAL_SETTLEMENT" ||
          priorSnap.data()?.billing_period !== proposed.billingPeriod ||
          !["UNPAID", "PARTIALLY_PAID", "PAID", "OVERDUE"].includes(priorSnap.data()?.invoice_status))) {
        throw conflict("SETTLEMENT_SOURCE_INVALID", "Hóa đơn nguồn tất toán không hợp lệ.");
      }
      const periodInvoices = periodInvoicesSnap.docs;
      const [periodMonth, periodYear] = proposed.billingPeriod.split("/");
      const legacyPeriodInvoiceId = `${proposed.roomId}_${periodYear}${periodMonth}`;
      const contractScopedPeriodInvoiceId = `${legacyPeriodInvoiceId}_${proposed.contractId}`;
      const settlementBaseId = `${proposed.roomId}_FINAL_${proposed.contractId}`;
      const cancelledWithRetainedFunds = periodInvoices.find((doc) => {
        const existing = doc.data();
        const belongsToContract = existing?.contract_id === proposed.contractId ||
          ((!existing?.contract_id || existing.contract_id === "") &&
            [legacyPeriodInvoiceId, contractScopedPeriodInvoiceId].includes(doc.id));
        return belongsToContract && existing?.invoice_status === "CANCELLED" &&
          Number.isSafeInteger(existing?.paid_amount) && existing.paid_amount > 0;
      });
      if (cancelledWithRetainedFunds) {
        throw conflict(
          "CANCELLED_INVOICE_FUNDS_REQUIRE_RECONCILIATION",
          "Kỳ này có hóa đơn đã hủy nhưng vẫn còn tiền đã nhận. Cần đối soát khoản tiền này trước khi lập lại để tránh thu trùng.",
        );
      }
      const activePeriodInvoices = periodInvoices.filter((doc) => doc.data()?.invoice_status !== "CANCELLED");
      if (proposed.invoiceType === "REGULAR" && periodInvoices.some((doc) => {
        const existing = doc.data();
        if (existing?.invoice_status === "CANCELLED") return false;
        return existing?.contract_id === proposed.contractId ||
          ((!existing?.contract_id || existing.contract_id === "") &&
            [legacyPeriodInvoiceId, contractScopedPeriodInvoiceId].includes(doc.id));
      })) {
        throw conflict("INVOICE_ALREADY_EXISTS", "Phòng đã có hóa đơn trong kỳ này.");
      }
      const relevantActiveInvoices = activePeriodInvoices.filter((doc) =>
        doc.data()?.contract_id === proposed.contractId && doc.id !== (proposed.priorInvoiceId ?? ""));
      if (proposed.invoiceType === "FINAL_SETTLEMENT" && relevantActiveInvoices.length > 0) {
        throw conflict("SETTLEMENT_PERIOD_CONFLICT", "Trong kỳ có hóa đơn khác chưa được đối chiếu.");
      }
      const baseId = proposed.invoiceType === "REGULAR" ? contractScopedPeriodInvoiceId : settlementBaseId;
      const relatedIds = new Set(periodInvoices
        .filter((doc) => doc.data()?.contract_id === proposed.contractId)
        .map((doc) => doc.id));
      let expectedId = baseId;
      let revision = 1;
      while (relatedIds.has(expectedId)) expectedId = `${baseId}_r${revision++}`;
      const legacyIdAllowed = proposed.invoiceType === "REGULAR" && invoiceId === legacyPeriodInvoiceId &&
        relatedIds.size === 0 && !periodInvoices.some((doc) => doc.id === legacyPeriodInvoiceId);
      if (invoiceId !== expectedId && !legacyIdAllowed) {
        throw conflict("INVOICE_ID_REVISION_INVALID", "Mã hóa đơn không khớp lần phát hành tiếp theo của hợp đồng.");
      }
      if (proposed.invoiceType === "FINAL_SETTLEMENT" && proposed.priorInvoiceId != null &&
          lines.some((line) => line.feeType !== "OTHER")) {
        throw invalid("SETTLEMENT_ADJUSTMENTS_ONLY", "Hóa đơn bổ sung chỉ nhận khoản phát sinh hoặc giảm giá do Owner xác nhận.");
      }

      const sourceByPath = new Map(uniqueSourceRefs.map((ref, i) => [ref.path, sourceSnaps[i]]));
      const signedAmounts = [];
      let rentLines = 0;
      let feeTypes = new Set();
      const detailIds = new Set();
      for (let index = 0; index < lines.length; index += 1) {
        const line = lines[index];
        if (!line || line.invoiceDetailId !== line.id || line.invoiceId !== invoiceId ||
            line.lineIndex !== index || line.contractId !== proposed.contractId ||
            line.ownerId !== ownerId || line.propertyId !== proposed.propertyId ||
            line.roomId !== proposed.roomId || line.tenantId !== proposed.tenantId ||
            line.tenantUserId !== proposed.tenantUserId || line.billingPeriod !== proposed.billingPeriod ||
            !Number.isSafeInteger(line.quantity) || line.quantity < 0 ||
            !Number.isSafeInteger(line.unitPrice) || line.unitPrice < 0 ||
            !Number.isSafeInteger(line.amount) || typeof line.description !== "string" ||
            line.description.trim() === "" || line.description.length > 120 || detailIds.has(line.id)) {
          throw invalid("INVOICE_LINE_INVALID", "Một khoản mục hóa đơn không hợp lệ.");
        }
        detailIds.add(line.id);
        const expectedId = line.feeType === "RENT" ? `${invoiceId}_0`
          : line.feeType === "ELECTRICITY" || line.feeType === "WATER" ? `${invoiceId}_${line.feeType}`
            : line.feeType === "SERVICE" && line.serviceId ? `${invoiceId}_SERVICE_${line.serviceId}`
              : line.feeType === "OTHER" ? line.id : null;
        if (expectedId && expectedId !== line.id && !(line.feeType === "SERVICE" &&
            line.utilityType && line.id === `${invoiceId}_${line.utilityType}`) ||
            line.feeType === "OTHER" && !new RegExp(`^${escapeRegExp(invoiceId)}_ADJUSTMENT_[0-2]$`).test(line.id)) {
          throw invalid("INVOICE_DETAIL_ID_INVALID", "Mã khoản mục không khớp hóa đơn.");
        }
        const calculatedAmount = line.quantity * line.unitPrice;
        if (!Number.isSafeInteger(calculatedAmount)) {
          throw invalid("INVOICE_LINE_AMOUNT_INVALID", "Thành tiền khoản mục vượt giới hạn hợp lệ.");
        }
        const expected = line.feeType === "OTHER" && line.chargeKind === "DISCOUNT"
          ? -line.unitPrice : calculatedAmount;
        if (expected !== line.amount || (line.feeType !== "OTHER" && line.amount < 0)) {
          throw invalid("INVOICE_LINE_AMOUNT_INVALID", "Thành tiền khoản mục không khớp số lượng và đơn giá.");
        }
        signedAmounts.push(line.amount);
        if (line.feeType === "RENT") {
          rentLines += 1;
          validateRentLine(line, proposed, contract);
        } else if (line.feeType === "ELECTRICITY" || line.feeType === "WATER") {
          if (feeTypes.has(line.feeType)) throw invalid("INVOICE_UTILITY_DUPLICATE", "Hóa đơn có khoản điện/nước trùng.");
          feeTypes.add(line.feeType);
          validateUtilityLine(line, proposed, contract, sourceByPath);
        } else if (line.feeType === "SERVICE") {
          validateServiceLine(line, proposed, sourceByPath);
        } else if (line.feeType === "OTHER") {
          if (!new Set(["SURCHARGE", "DISCOUNT"]).has(line.chargeKind) ||
              (line.chargeKind === "DISCOUNT" && role !== "OWNER") || line.quantity !== 1 || line.unitPrice <= 0) {
            throw forbidden("INVOICE_ADJUSTMENT_FORBIDDEN", "Khoản giảm giá chỉ do Owner lập; dữ liệu khoản tiền không hợp lệ.");
          }
        } else throw invalid("INVOICE_FEE_TYPE_INVALID", "Loại khoản mục hóa đơn không được hỗ trợ.");
      }
      const total = signedAmounts.reduce((sum, amount) => sum + amount, 0);
      if (!Number.isSafeInteger(total) || total !== proposed.totalAmount || total < 0 || lines.length < 1 || lines.length > 7 ||
          (proposed.invoiceType === "REGULAR" && rentLines !== 1) ||
          (proposed.invoiceType === "FINAL_SETTLEMENT" && proposed.priorInvoiceId == null && rentLines !== 1) ||
          (proposed.invoiceType === "FINAL_SETTLEMENT" && proposed.priorInvoiceId != null && rentLines !== 0)) {
        throw invalid("INVOICE_TOTAL_INVALID", "Tổng hóa đơn hoặc khoản tiền thuê không hợp lệ.");
      }
      if (proposed.invoiceType === "FINAL_SETTLEMENT" && role !== "OWNER") {
        throw forbidden("FINAL_SETTLEMENT_OWNER_ONLY", "Chỉ Owner được phát hành hóa đơn tất toán.");
      }
      if (proposed.invoiceType === "FINAL_SETTLEMENT" && total <= 0) {
        throw invalid("SETTLEMENT_TOTAL_INVALID", "Hóa đơn tất toán phải lớn hơn 0đ.");
      }
      if (typeof ownerUserId !== "string" || !ownerUserId || ownerUserId.includes("/")) {
        throw conflict("OWNER_MAPPING_INVALID", "Không xác minh được tài khoản Owner.");
      }

      const now = FieldValue.serverTimestamp();
      const invoice = {
        invoice_id: invoiceId, invoice_type: proposed.invoiceType,
        room_id: proposed.roomId, contract_id: proposed.contractId,
        tenant_id: proposed.tenantId, tenant_user_id: tenantUserId,
        owner_id: ownerId, property_id: proposed.propertyId,
        property_name: safeText(proposed.propertyName, 160), room_code: safeText(proposed.roomCode, 80),
        tenant_name: safeText(proposed.tenantName, 160), monthly_rent_snapshot: proposed.monthlyRent,
        request_fingerprint: requestFingerprint,
        final_settlement_contract_id: proposed.invoiceType === "FINAL_SETTLEMENT" ? proposed.contractId : null,
        final_settlement_tenant_id: proposed.invoiceType === "FINAL_SETTLEMENT" ? proposed.tenantId : null,
        final_settlement_prior_invoice_id: proposed.priorInvoiceId ?? null,
        final_settlement_move_out_date: proposed.moveOutDate ?? null,
        rent_calculation_method: proposed.rentCalculationMethod,
        rent_days: proposed.rentDays, rent_period_days: proposed.rentPeriodDays,
        rent_start_date: proposed.rentStartDate, rent_end_date: proposed.rentEndDate,
        electricity_billing_mode: proposed.electricityMode,
        water_billing_mode: proposed.waterMode,
        electricity_person_count: proposed.electricityPersonCount ?? null,
        water_person_count: proposed.waterPersonCount ?? null,
        billing_period: proposed.billingPeriod, period_start: proposed.periodStart,
        period_end: proposed.periodEnd, total_amount: total,
        paid_amount: 0, remaining_amount: total, detail_count: lines.length,
        detail_ids: lines.map((line) => line.id),
        line_items: lines.map((line) => ({ ...line.raw, tenant_user_id: tenantUserId })),
        created_by: actorUid, created_at: now, issued_at: now,
        due_date: proposed.dueDate, invoice_status: "UNPAID", updated_at: now,
        cancellation_reason: null, confirmed_by: null,
      };
      tx.create(invoiceRef, invoice);
      for (let index = 0; index < lines.length; index += 1) {
        const line = lines[index];
        tx.create(detailRefs[index], { ...line.raw, invoice_detail_id: line.id,
          line_index: index, invoice_id: invoiceId, contract_id: proposed.contractId,
          tenant_id: proposed.tenantId, tenant_user_id: tenantUserId,
          room_id: proposed.roomId,
          owner_id: ownerId, property_id: proposed.propertyId,
          billing_period: proposed.billingPeriod });
      }
      tx.update(summaryRef, { unpaid_invoice_count: summary.unpaid_invoice_count + 1,
        updated_at: now, last_operation_type: "INVOICE_ISSUED",
        last_operation_id: invoiceId, last_invoice_id: invoiceId });
      const recipients = [["OWNER", ownerUserId, false]];
      if (tenantUserId) recipients.push(["TENANT", tenantUserId, true]);
      for (const [recipient, userId, isTenant] of recipients) {
        tx.create(db.collection("Notifications").doc(`${invoiceId}_${recipient}`), {
          notification_id: `${invoiceId}_${recipient}`, notification_type: "INVOICE_ISSUED",
          recipient_user_id: userId, recipient_role: recipient, owner_id: ownerId,
          tenant_id: proposed.tenantId, invoice_id: invoiceId,
          billing_period: proposed.billingPeriod,
          title: isTenant ? "Hóa đơn mới" : "Hóa đơn đã phát hành",
          body: isTenant ? `Hóa đơn kỳ ${proposed.billingPeriod} đã được phát hành.` : `Đã phát hành hóa đơn kỳ ${proposed.billingPeriod}.`,
          is_read: false, read_at: null, created_at: now,
        });
      }
      return { invoiceId, totalAmount: total, status: "UNPAID" };
    });
  }

  async recordCashPayment({ invoiceId, ownerId, actorUid, input }) {
    const invoiceRef = this.db.collection("Invoices").doc(invoiceId);
    const paymentRef = this.db.collection("PaymentTransactions").doc(input.paymentId);
    const notificationRef = this.db.collection("Notifications")
      .doc(`${invoiceId}_PAYMENT_${input.paymentId}`);
    const initial = await invoiceRef.get();
    const contractId = initial.data()?.contract_id;
    if (!initial.exists || initial.data()?.owner_id !== ownerId ||
        typeof contractId !== "string" || !contractId) throw notFound();
    const summaryRef = this.db.collection("ContractBillingSummaries").doc(contractId);
    const onlineLockRef = this.db.collection("PayOSInvoiceLocks").doc(invoiceId);

    return this.db.runTransaction(async (tx) => {
      const [invoiceSnap, paymentSnap, notificationSnap, summarySnap, onlineLockSnap] = await Promise.all([
        tx.get(invoiceRef), tx.get(paymentRef), tx.get(notificationRef),
        this.summariesEnabled ? tx.get(summaryRef) : Promise.resolve(null),
        tx.get(onlineLockRef),
      ]);
      const invoice = invoiceSnap.data();
      if (!invoiceSnap.exists || invoice?.owner_id !== ownerId ||
          invoice?.contract_id !== contractId) throw notFound();
      if (["CREATING", "CREATE_UNCERTAIN", "PENDING", "PROCESSING", "UNDERPAID"].includes(onlineLockSnap.data()?.status)) {
        throw conflict("PAYOS_CHECKOUT_ACTIVE", "Hóa đơn đang có payment link payOS. Hãy hủy hoặc đối soát link trước khi ghi nhận tiền mặt.");
      }
      if (paymentSnap.exists) {
        const old = paymentSnap.data();
        if (old.invoice_id === invoiceId && old.owner_id === ownerId &&
            old.amount === input.amount && old.payment_method === "CASH" &&
            old.confirmed_by === actorUid && notificationSnap.exists) {
          return { invoiceId, paymentId: input.paymentId, idempotent: true };
        }
        throw conflict("PAYMENT_ID_CONFLICT", "Mã giao dịch đã được sử dụng.");
      }
      if (notificationSnap.exists) throw conflict("PAYMENT_NOTIFICATION_CONFLICT", "Thông báo giao dịch đã tồn tại.");

      const total = invoice.total_amount;
      const paid = invoice.paid_amount ?? 0;
      const remaining = invoice.remaining_amount ?? (Number.isSafeInteger(total) && Number.isSafeInteger(paid) ? total - paid : null);
      if (!Number.isSafeInteger(total) || !Number.isSafeInteger(paid) ||
          !Number.isSafeInteger(remaining) || total <= 0 || paid < 0 ||
          remaining <= 0 || paid + remaining !== total || input.amount > remaining ||
          !["UNPAID", "PARTIALLY_PAID", "OVERDUE"].includes(invoice.invoice_status)) {
        throw conflict("INVOICE_BALANCE_CHANGED", "Số dư hóa đơn đã thay đổi. Hãy tải lại hóa đơn.");
      }
      const summary = summarySnap?.data();
      if (this.summariesEnabled && (!summarySnap?.exists || summary?.initialized !== true ||
          summary?.schema_version !== 2 || summary?.owner_id !== ownerId ||
          summary?.contract_id !== contractId || !Number.isSafeInteger(summary?.unpaid_invoice_count) ||
          summary.unpaid_invoice_count < 1)) {
        throw conflict("BILLING_SUMMARY_INVALID", "Sổ hóa đơn chưa được xác minh.");
      }
      const nextPaid = paid + input.amount;
      const nextRemaining = total - nextPaid;
      const now = FieldValue.serverTimestamp();
      tx.create(paymentRef, {
        transaction_id: input.paymentId, invoice_id: invoiceId,
        contract_id: contractId, tenant_id: invoice.tenant_id,
        tenant_user_id: invoice.tenant_user_id, owner_id: ownerId,
        property_id: invoice.property_id, room_id: invoice.room_id,
        billing_period: invoice.billing_period, amount: input.amount,
        payment_method: "CASH", transaction_status: "SUCCESS",
        confirmed_by: actorUid, confirmed_at: now,
        paid_at: Timestamp.fromDate(input.paidAt), created_at: now, note: input.note,
      });
      tx.update(invoiceRef, {
        paid_amount: nextPaid, remaining_amount: nextRemaining,
        invoice_status: nextRemaining === 0 ? "PAID" : "PARTIALLY_PAID",
        last_payment_transaction_id: input.paymentId, updated_at: now,
      });
      if (this.summariesEnabled) tx.update(summaryRef, {
        unpaid_invoice_count: nextRemaining === 0 ? summary.unpaid_invoice_count - 1 : summary.unpaid_invoice_count,
        updated_at: now, last_operation_type: "PAYMENT_RECORDED",
        last_operation_id: input.paymentId, last_invoice_id: invoiceId,
      });
      if (typeof invoice.tenant_user_id === "string" && invoice.tenant_user_id) {
        tx.create(notificationRef, {
          notification_id: notificationRef.id, notification_type: "INVOICE_PAYMENT_RECEIVED",
          recipient_user_id: invoice.tenant_user_id, recipient_role: "TENANT",
          owner_id: ownerId, tenant_id: invoice.tenant_id, invoice_id: invoiceId,
          payment_transaction_id: input.paymentId, title: "Đã xác nhận thanh toán",
          body: "Chủ nhà đã xác nhận khoản thanh toán tiền mặt.",
          is_read: false, read_at: null, created_at: now,
        });
      }
      return { invoiceId, paymentId: input.paymentId, paidAmount: nextPaid, remainingAmount: nextRemaining, idempotent: false };
    });
  }

  async deleteInvoice({ invoiceId, ownerId, actorUid, reason }) {
    const invoiceRef = this.db.collection("Invoices").doc(invoiceId);
    const pointerRef = this.db.collection("InvoiceDeletionAuditPointers").doc(invoiceId);
    const auditRef = this.db.collection("InvoiceDeletionAudits").doc();

    return this.db.runTransaction(async (tx) => {
      const [invoiceSnap, pointerSnap] = await Promise.all([
        tx.get(invoiceRef), tx.get(pointerRef),
      ]);
      if (!invoiceSnap.exists) {
        const pointer = pointerSnap.data();
        if (pointer?.owner_id === ownerId && typeof pointer?.deletion_id === "string") {
          return { invoiceId, deletionId: pointer.deletion_id, alreadyCancelled: true };
        }
        throw notFound();
      }
      const invoice = invoiceSnap.data();
      if (invoice?.owner_id !== ownerId) throw notFound();
      if (invoice.invoice_status === "CANCELLED" && pointerSnap.data()?.owner_id === ownerId) {
        return { invoiceId, deletionId: pointerSnap.data().deletion_id, alreadyCancelled: true };
      }
      const contractId = invoice.contract_id;
      if (typeof contractId !== "string" || !contractId) {
        throw invalid("INVOICE_CONTRACT_INVALID", "Hợp đồng của hóa đơn không hợp lệ.");
      }

      const detailsQuery = this.db.collection("InvoiceDetails").where("invoice_id", "==", invoiceId);
      const paymentsQuery = this.db.collection("PaymentTransactions").where("invoice_id", "==", invoiceId);
      const notificationsQuery = this.db.collection("Notifications").where("invoice_id", "==", invoiceId);
      const summaryRef = this.db.collection("ContractBillingSummaries").doc(contractId);
      const onlineLockRef = this.db.collection("PayOSInvoiceLocks").doc(invoiceId);
      const [detailsSnap, paymentsSnap, notificationsSnap, summarySnap, onlineLockSnap] = await Promise.all([
        tx.get(detailsQuery), tx.get(paymentsQuery), tx.get(notificationsQuery),
        this.summariesEnabled ? tx.get(summaryRef) : Promise.resolve(null),
        tx.get(onlineLockRef),
      ]);
      if (["CREATING", "CREATE_UNCERTAIN", "PENDING", "PROCESSING", "UNDERPAID"].includes(onlineLockSnap.data()?.status)) {
        throw conflict("PAYOS_CHECKOUT_ACTIVE", "Hóa đơn có payment link payOS chưa được hủy hoặc đối soát.");
      }

      const total = invoice.total_amount;
      const paid = invoice.paid_amount ?? 0;
      const remaining = invoice.remaining_amount ??
        (Number.isSafeInteger(total) && Number.isSafeInteger(paid) ? total - paid : null);
      const status = invoice.invoice_status;
      const statusConsistent =
        (status === "UNPAID" && paid === 0 && remaining === total) ||
        (status === "OVERDUE" && remaining > 0) ||
        (status === "PARTIALLY_PAID" && paid > 0 && remaining > 0) ||
        (status === "PAID" && paid === total && remaining === 0);
      if (!Number.isSafeInteger(total) || total <= 0 || !Number.isSafeInteger(paid) ||
          !Number.isSafeInteger(remaining) || paid < 0 || remaining < 0 || paid + remaining !== total ||
          !statusConsistent || !["UNPAID", "PARTIALLY_PAID", "PAID", "OVERDUE"].includes(status)) {
        throw conflict("INVOICE_BALANCE_INVALID", "Số dư hoặc trạng thái hóa đơn không hợp lệ; cần đối soát trước khi xóa.");
      }
      if (paid > 0 && (!reason || reason.length < 5)) {
        throw invalid("INVOICE_DELETE_REASON_REQUIRED", "Vui lòng nhập lý do xóa hóa đơn đã phát sinh thanh toán (ít nhất 5 ký tự).");
      }

      const paymentSnapshots = paymentsSnap.docs.map((doc) => ({
        ...doc.data(), transaction_id: doc.id,
      }));
      const allocatedPaymentTotal = paymentSnapshots
        .filter((payment) => payment.transaction_status === "SUCCESS")
        .reduce((sum, payment) => sum + payment.amount, 0);
      const paymentsValid = paymentSnapshots.length <= 100 && paymentSnapshots.every((payment) =>
        payment.invoice_id === invoiceId && payment.contract_id === contractId &&
        payment.owner_id === ownerId && Number.isSafeInteger(payment.amount) && payment.amount > 0 &&
        ((payment.transaction_status === "SUCCESS" && payment.payment_method === "CASH" &&
          typeof payment.confirmed_by === "string" && payment.confirmed_by.length > 0) ||
         (payment.transaction_status === "SUCCESS" && payment.payment_method === "PAYOS" &&
          payment.provider === "payOS" && typeof payment.provider_reference === "string" &&
          Number.isSafeInteger(payment.provider_order_code)) ||
         (payment.transaction_status === "SUCCESS_UNALLOCATED" && payment.payment_method === "PAYOS" &&
          payment.provider === "payOS" && payment.needs_reconciliation === true &&
          typeof payment.provider_reference === "string")));
      if (!paymentsValid || allocatedPaymentTotal !== paid ||
          (paid === 0 && paymentSnapshots.some((payment) => payment.transaction_status === "SUCCESS"))) {
        throw conflict("INVOICE_PAYMENT_LEDGER_INVALID", "Lịch sử thanh toán không khớp hóa đơn; thao tác bị chặn để bảo toàn dữ liệu.");
      }

      const embeddedLines = Array.isArray(invoice.line_items) ? invoice.line_items : [];
      const detailSnapshots = detailsSnap.docs.map((doc) => doc.data());
      if (detailsSnap.size > 100 || notificationsSnap.size > 100) {
        throw conflict("INVOICE_DEPENDENCIES_TOO_LARGE", "Hóa đơn có quá nhiều dữ liệu liên quan để hủy an toàn.");
      }
      const detailRowsValid = detailsSnap.docs.every((doc) => {
        const detail = doc.data();
        return detail.invoice_id === invoiceId && detail.owner_id === ownerId &&
          detail.contract_id === contractId &&
          // Older Hybrid API writes omitted room_id from normalized details.
          // The invoice is still authoritative for that relation, while any
          // explicit detail room must match exactly.
          (detail.room_id == null || detail.room_id === invoice.room_id) &&
          detail.property_id === invoice.property_id && detail.tenant_id === invoice.tenant_id &&
          Number.isSafeInteger(detail.amount);
      });
      const detailIds = invoice.detail_ids;
      const idsValid = detailIds === undefined ||
        (Array.isArray(detailIds) && new Set(detailIds).size === detailIds.length &&
          detailIds.every((id) => typeof id === "string" && detailsSnap.docs.some((doc) => doc.id === id)));
      const embeddedValid = embeddedLines.length === 0 ||
        (embeddedLines.length <= 7 && embeddedLines.every((line) => Number.isSafeInteger(line.amount)) &&
          embeddedLines.reduce((sum, line) => sum + line.amount, 0) === total);
      const normalizedValid = embeddedLines.length > 0 ||
        (detailsSnap.size >= 1 && detailSnapshots.reduce((sum, line) => sum + line.amount, 0) === total);
      if (!detailRowsValid || !idsValid || !embeddedValid || !normalizedValid ||
          (invoice.detail_count !== undefined && invoice.detail_count !== embeddedLines.length &&
            invoice.detail_count !== detailsSnap.size)) {
        throw conflict("INVOICE_DETAILS_INVALID", "Chi tiết hóa đơn thiếu hoặc không khớp; không thể hủy an toàn.");
      }
      for (const noticeSnap of notificationsSnap.docs) {
        const notice = noticeSnap.data();
        if (notice.invoice_id !== invoiceId || notice.owner_id !== ownerId ||
            !["INVOICE_ISSUED", "INVOICE_PAYMENT_RECEIVED"].includes(notice.notification_type)) {
          throw conflict("INVOICE_NOTICE_INVALID", "Thông báo liên quan không khớp hóa đơn; cần kiểm tra trước.");
        }
      }
      if (this.summariesEnabled) {
        const summary = summarySnap?.data();
        if (!summarySnap?.exists || summary?.initialized !== true || summary?.schema_version !== 2 ||
            summary?.owner_id !== ownerId || summary?.contract_id !== contractId ||
            !Number.isSafeInteger(summary?.unpaid_invoice_count) || summary.unpaid_invoice_count < (remaining > 0 ? 1 : 0)) {
          throw conflict("BILLING_SUMMARY_INVALID", "Sổ hóa đơn chưa được đối soát; không thể hủy.");
        }
      }

      const now = FieldValue.serverTimestamp();
      const audit = {
        deletion_id: auditRef.id, invoice_id: invoiceId, owner_id: ownerId,
        contract_id: contractId, deletion_type: paid > 0 ? "CANCELLED_WITH_PAYMENTS" : "DELETED_UNPAID",
        deleted_by: actorUid, deleted_at: now, reason: reason || null,
        invoice_snapshot: invoice, detail_snapshots: embeddedLines.length > 0 ? embeddedLines : detailSnapshots,
        payment_snapshots: paymentSnapshots, retained_amount_received: paid,
        refund_issued: false,
      };
      tx.create(auditRef, audit);
      tx.set(pointerRef, { deletion_id: auditRef.id, invoice_id: invoiceId,
        owner_id: ownerId, contract_id: contractId, deleted_by: actorUid, deleted_at: now });
      for (const detail of detailsSnap.docs) tx.delete(detail.ref);
      for (const notice of notificationsSnap.docs) tx.delete(notice.ref);
      // Keep the invoice as an auditable tombstone when cash was received.
      // The payment rows remain linked to this record and are never refunded.
      if (paid > 0) {
        tx.update(invoiceRef, { invoice_status: "CANCELLED", cancelled_at: now,
          cancelled_by: actorUid, cancellation_reason: reason, deletion_id: auditRef.id,
          active: false, updated_at: now });
      } else {
        tx.delete(invoiceRef);
      }
      if (this.summariesEnabled && remaining > 0) {
        tx.update(summaryRef, { unpaid_invoice_count: summarySnap.data().unpaid_invoice_count - 1,
          updated_at: now, last_operation_type: "INVOICE_CANCELLED",
          last_operation_id: invoiceId, last_invoice_id: invoiceId });
      }
      return { invoiceId, deletionId: auditRef.id, cancelled: paid > 0,
        retainedAmountReceived: paid, refundIssued: false };
    });
  }}

function invalid(code, message) { const error = new Error(message); error.code = code; error.status = 400; return error; }
function conflict(code, message) { const error = new Error(message); error.code = code; error.status = 409; return error; }
function forbidden(code, message) { const error = new Error(message); error.code = code; error.status = 403; return error; }
function notFound() { const error = new Error("Không tìm thấy hóa đơn."); error.code = "INVOICE_NOT_FOUND"; error.status = 404; return error; }

function safeText(value, max) { return typeof value === "string" ? value.trim().slice(0, max) : ""; }
function stableJson(value) {
  if (value instanceof Date) return value.toISOString();
  if (Array.isArray(value)) return `[${value.map(stableJson).join(",")}]`;
  if (value && typeof value === "object") {
    return `{${Object.keys(value).sort().map((key) => `${JSON.stringify(key)}:${stableJson(value[key])}`).join(",")}}`;
  }
  return JSON.stringify(value);
}
function escapeRegExp(value) { return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"); }
function sameDate(a, b) { return dateOnly(a)?.getTime() === dateOnly(b)?.getTime(); }
function dateOnly(value, vietnamCalendar = false) {
  const date = value?.toDate instanceof Function ? value.toDate() : value instanceof Date ? value : new Date(value);
  if (!Number.isFinite(date.getTime())) return null;
  const adjusted = vietnamCalendar ? new Date(date.getTime() + 7 * 60 * 60 * 1000) : date;
  return new Date(Date.UTC(adjusted.getUTCFullYear(), adjusted.getUTCMonth(), adjusted.getUTCDate()));
}
function validateRentLine(line, invoice, contract) {
  const monthly = contract.monthly_rent;
  const start = dateOnly(contract.start_date, true);
  const endSource = dateOnly(contract.end_date, true);
  const periodStart = dateOnly(invoice.periodStart);
  const periodEnd = dateOnly(invoice.periodEnd);
  const cutoff = invoice.moveOutDate ? dateOnly(invoice.moveOutDate) : null;
  if (!Number.isSafeInteger(monthly) || monthly < 0 || !start || !endSource || !periodStart || !periodEnd) {
    throw invalid("RENT_SOURCE_INVALID", "Giá thuê hoặc thời hạn hợp đồng không hợp lệ.");
  }
  const end = cutoff && cutoff < endSource ? cutoff : endSource;
  const activeStart = start > periodStart ? start : periodStart;
  const activeEnd = end < periodEnd ? end : periodEnd;
  const days = Math.floor((activeEnd - activeStart) / 86400000) + 1;
  const periodDays = periodEnd.getUTCDate();
  const amount = invoice.rentCalculationMethod === "FULL_MONTH" ? monthly :
    Number((BigInt(monthly) * BigInt(days)) / BigInt(periodDays));
  if (days < 1 || line.quantity !== 1 || line.unitPrice !== amount || line.amount !== amount ||
      line.monthly_rent_snapshot !== monthly || line.rent_calculation_method !== invoice.rentCalculationMethod ||
      line.rent_days !== days || line.rent_period_days !== periodDays ||
      !sameDate(line.rent_start_date, activeStart) || !sameDate(line.rent_end_date, activeEnd) ||
      invoice.rentDays !== days || invoice.rentPeriodDays !== periodDays ||
      !sameDate(invoice.rentStartDate, activeStart) || !sameDate(invoice.rentEndDate, activeEnd)) {
    throw invalid("RENT_SNAPSHOT_INVALID", "Snapshot tiền thuê không khớp hợp đồng và kỳ hóa đơn.");
  }
}
function validateUtilityLine(line, invoice, contract, sourceByPath) {
  const mode = line.feeType === "ELECTRICITY" ? invoice.electricityMode : invoice.waterMode;
  if (line.utilityPriceSource === "OWNER_INVOICE_INPUT") {
    const peopleMode = mode === "BY_PERSON";
    const personCount = line.feeType === "ELECTRICITY" ? invoice.electricityPersonCount : invoice.waterPersonCount;
    if (!(["BY_PERSON", "FIXED_PER_ROOM"].includes(mode)) || line.serviceId || line.appliedServiceId ||
        line.utilityReadingId || line.utilityRateId || line.previous_reading != null || line.current_reading != null ||
        (peopleMode ? line.unit !== "người" || line.personCount !== personCount || line.quantity !== personCount ||
          !Number.isSafeInteger(personCount) || personCount < 1 || personCount > 100 :
          line.unit !== "tháng" || line.quantity !== 1 || line.personCount != null)) {
      throw invalid("UTILITY_INPUT_INVALID", "Khoản điện/nước nhập trực tiếp không khớp phương thức tính.");
    }
    if (peopleMode && Number.isSafeInteger(contract.occupant_count) && contract.occupant_count !== personCount) {
      throw invalid("UTILITY_OCCUPANTS_INVALID", "Số người không khớp hợp đồng.");
    }
    return;
  }
  const reading = sourceByPath.get(`UtilityReadings/${line.utilityReadingId}`)?.data();
  const rate = sourceByPath.get(`UtilityRates/${line.utilityRateId}`)?.data();
  if (!reading || !rate || !line.utilityReadingId || !line.utilityRateId ||
      line.utilityReadingId !== `${invoice.roomId}_${invoice.billingPeriod.split("/")[1]}${invoice.billingPeriod.split("/")[0]}_${line.feeType}` ||
      reading.room_id !== invoice.roomId || reading.property_id !== invoice.propertyId ||
      reading.billing_period !== invoice.billingPeriod || reading.utility_type !== line.feeType ||
      reading.reading_status !== "CONFIRMED" || reading.unit !== line.unit ||
      !Number.isSafeInteger(reading.previous_reading) || reading.previous_reading < 0 ||
      !Number.isSafeInteger(reading.current_reading) || reading.current_reading < reading.previous_reading ||
      reading.previous_reading !== line.previous_reading || reading.current_reading !== line.current_reading ||
      line.quantity !== line.current_reading - line.previous_reading || rate.utility_type !== line.feeType ||
      rate.property_id !== invoice.propertyId || rate.unit !== line.unit || rate.unit_price !== line.unitPrice ||
      !Number.isSafeInteger(rate.unit_price) || rate.unit_price <= 0 ||
      !dateOnly(rate.effective_from) ||
      dateOnly(rate.effective_from) > dateOnly(invoice.periodEnd) ||
      rate.effective_to && dateOnly(rate.effective_to) < dateOnly(invoice.periodStart) ||
      !["ELECTRICITY", "WATER"].includes(line.feeType) ||
      mode !== (line.feeType === "ELECTRICITY" ? "BY_KWH" : "BY_M3")) {
    throw invalid("UTILITY_SOURCE_INVALID", "Chỉ số hoặc đơn giá điện/nước chưa được xác nhận cho đúng kỳ.");
  }
}
function validateServiceLine(line, invoice, sourceByPath) {
  const service = sourceByPath.get(`Services/${line.serviceId}`)?.data();
  const application = line.appliedServiceId
    ? sourceByPath.get(`AppliedServices/${line.appliedServiceId}`)?.data() : null;
  const periodStart = dateOnly(invoice.periodStart);
  const periodEnd = dateOnly(invoice.periodEnd);
  if (!service || service.owner_id !== invoice.ownerId || service.service_status !== "ACTIVE" ||
      !["FIXED", "METERED", "PER_USE"].includes(service.pricing_type) ||
      service.scope_type === "SELECTED_PROPERTIES" && !service.property_ids?.includes(invoice.propertyId) ||
      service.scope_type === "SELECTED_ROOMS" && !service.room_ids?.includes(invoice.roomId) ||
      !["ENTIRE_SYSTEM", "SELECTED_PROPERTIES", "SELECTED_ROOMS"].includes(service.scope_type) ||
      service.unit !== line.unit || ["kwh", "m³", "m3"].includes(String(line.unit).toLowerCase()) ||
      (application ? application.service_id !== line.serviceId || application.room_id !== invoice.roomId ||
        application.property_id !== invoice.propertyId || application.price !== line.unitPrice ||
        !dateOnly(application.effective_from) || dateOnly(application.effective_from) > periodEnd ||
        application.effective_to && dateOnly(application.effective_to) < periodStart : service.price !== line.unitPrice) ||
      service.pricing_type === "FIXED" && line.quantity !== 1 ||
      line.utilityType && !["ELECTRICITY", "WATER"].includes(line.utilityType)) {
    throw invalid("SERVICE_SOURCE_INVALID", "Dịch vụ hoặc đơn giá không áp dụng cho phòng/kỳ này.");
  }
}

module.exports = { BillingRepository };
