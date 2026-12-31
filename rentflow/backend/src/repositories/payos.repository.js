"use strict";

const { createHash, randomInt } = require("node:crypto");
const { FieldValue, Timestamp } = require("firebase-admin/firestore");

const ACTIVE_ORDER_STATES = new Set(["CREATING", "CREATE_UNCERTAIN", "PENDING", "PROCESSING", "UNDERPAID"]);

class PayosRepository {
  constructor(db, { now = () => Date.now(), makeOrderCode = () => randomInt(100_000_000, 999_999_999) } = {}) {
    this.db = db;
    this.now = now;
    this.makeOrderCode = makeOrderCode;
  }

  async getOwnerChannel(ownerId) {
    const snap = await this.db.collection("OwnerPayOSChannels").doc(ownerId).get();
    return snap.exists ? snap.data() : null;
  }

  async beginOwnerChannelVerification({ ownerId, verificationId, credentialEnvelope, actorUid }) {
    const ref = this.db.collection("OwnerPayOSChannels").doc(ownerId);
    const auditRef = this.db.collection("PayOSChannelAudits").doc();
    await this.db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      const current = snap.data() || {};
      if (current.pending_verification_id) {
        throw operationError(409, "PAYOS_CONNECTION_IN_PROGRESS", "Đang có một yêu cầu xác minh payOS khác.");
      }
      tx.set(ref, {
        owner_id: ownerId,
        connection_status: current.connection_status === "CONNECTED" ? "CONNECTED" : "VERIFYING",
        enabled: current.connection_status === "CONNECTED" && current.enabled === true,
        pending_encrypted_credentials: credentialEnvelope,
        pending_verification_id: verificationId,
        pending_verification_webhook_seen: false,
        pending_verification_started_at: FieldValue.serverTimestamp(),
        updated_at: FieldValue.serverTimestamp(),
      }, { merge: true });
      tx.create(auditRef, {
        audit_id: auditRef.id, owner_id: ownerId, actor_uid: actorUid,
        action: "CHANNEL_VERIFICATION_STARTED", created_at: FieldValue.serverTimestamp(),
      });
    });
  }

  async markOwnerChannelVerificationWebhook({ ownerId, verificationId }) {
    const ref = this.db.collection("OwnerPayOSChannels").doc(ownerId);
    return this.db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists || snap.data()?.pending_verification_id !== verificationId ||
          !snap.data()?.pending_encrypted_credentials) {
        throw operationError(409, "PAYOS_VERIFICATION_STALE", "Yêu cầu xác minh payOS đã hết hiệu lực.");
      }
      tx.update(ref, {
        pending_verification_webhook_seen: true,
        pending_verification_webhook_seen_at: FieldValue.serverTimestamp(),
        updated_at: FieldValue.serverTimestamp(),
      });
      return true;
    });
  }

  async completeOwnerChannelVerification({ ownerId, verificationId, accountDetails, actorUid }) {
    const ref = this.db.collection("OwnerPayOSChannels").doc(ownerId);
    const auditRef = this.db.collection("PayOSChannelAudits").doc();
    const now = FieldValue.serverTimestamp();
    await this.db.runTransaction(async (tx) => {
      const previous = await tx.get(ref);
      const current = previous.data() || {};
      if (!previous.exists || current.pending_verification_id !== verificationId ||
          current.pending_verification_webhook_seen !== true || !current.pending_encrypted_credentials) {
        throw operationError(409, "PAYOS_VERIFICATION_NOT_CONFIRMED", "PayOS chưa xác minh webhook cho kênh này.");
      }
      tx.set(ref, {
        owner_id: ownerId,
        encrypted_credentials: current.pending_encrypted_credentials,
        connection_status: "CONNECTED",
        enabled: current.connection_status === "CONNECTED" && current.enabled === true,
        account_name: safeText(accountDetails.accountName, 160),
        account_number: safeText(accountDetails.accountNumber, 64),
        bank_name: safeText(accountDetails.shortName || accountDetails.name, 120),
        connected_at: current.connected_at || now,
        pending_encrypted_credentials: FieldValue.delete(),
        pending_verification_id: FieldValue.delete(),
        pending_verification_webhook_seen: FieldValue.delete(),
        pending_verification_webhook_seen_at: FieldValue.delete(),
        pending_verification_started_at: FieldValue.delete(),
        verification_previous_status: FieldValue.delete(),
        updated_at: now,
      }, { merge: true });
      tx.create(auditRef, {
        audit_id: auditRef.id, owner_id: ownerId, actor_uid: actorUid,
        action: "CHANNEL_CONNECTED_OR_ROTATED", created_at: now,
      });
    });
    return this.getOwnerChannel(ownerId);
  }

  async failOwnerChannelVerification({ ownerId, verificationId, actorUid, failureCode }) {
    const ref = this.db.collection("OwnerPayOSChannels").doc(ownerId);
    const auditRef = this.db.collection("PayOSChannelAudits").doc();
    await this.db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      const current = snap.data();
      if (!snap.exists || current?.pending_verification_id !== verificationId) return;
      const hadConnectedCredentials = Boolean(current.encrypted_credentials) &&
        ["CONNECTED", "DISCONNECTED"].includes(current.connection_status);
      tx.update(ref, {
        connection_status: hadConnectedCredentials ? current.connection_status : "NOT_CONNECTED",
        enabled: hadConnectedCredentials && current.connection_status === "CONNECTED" && current.enabled === true,
        pending_encrypted_credentials: FieldValue.delete(),
        pending_verification_id: FieldValue.delete(),
        pending_verification_webhook_seen: FieldValue.delete(),
        pending_verification_webhook_seen_at: FieldValue.delete(),
        pending_verification_started_at: FieldValue.delete(),
        updated_at: FieldValue.serverTimestamp(),
      });
      tx.create(auditRef, {
        audit_id: auditRef.id, owner_id: ownerId, actor_uid: actorUid,
        action: "CHANNEL_VERIFICATION_FAILED",
        failure_code: safeFailureCode(failureCode), created_at: FieldValue.serverTimestamp(),
      });
    });
  }

  async setOwnerChannelEnabled({ ownerId, enabled, actorUid }) {
    const ref = this.db.collection("OwnerPayOSChannels").doc(ownerId);
    const auditRef = this.db.collection("PayOSChannelAudits").doc();
    await this.db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      const channel = snap.data();
      if (!snap.exists || channel?.connection_status !== "CONNECTED" || !channel?.encrypted_credentials) {
        throw operationError(409, "PAYOS_NOT_CONNECTED", "Hãy kết nối payOS trước khi bật thanh toán.");
      }
      tx.update(ref, { enabled, updated_at: FieldValue.serverTimestamp() });
      tx.create(auditRef, {
        audit_id: auditRef.id, owner_id: ownerId, actor_uid: actorUid,
        action: enabled ? "CHANNEL_ENABLED" : "CHANNEL_DISABLED",
        created_at: FieldValue.serverTimestamp(),
      });
    });
    return this.getOwnerChannel(ownerId);
  }

  async disconnectOwnerChannel({ ownerId, actorUid }) {
    const ref = this.db.collection("OwnerPayOSChannels").doc(ownerId);
    const auditRef = this.db.collection("PayOSChannelAudits").doc();
    await this.db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists) return;
      tx.update(ref, {
        enabled: false, connection_status: "DISCONNECTED",
        disconnected_at: FieldValue.serverTimestamp(), updated_at: FieldValue.serverTimestamp(),
      });
      tx.create(auditRef, {
        audit_id: auditRef.id, owner_id: ownerId, actor_uid: actorUid,
        action: "CHANNEL_DISCONNECTED", created_at: FieldValue.serverTimestamp(),
      });
    });
  }

  async reserveCheckout({ invoiceId, tenantUser, rateLimit = 8 }) {
    const invoiceRef = this.db.collection("Invoices").doc(invoiceId);
    const lockRef = this.db.collection("PayOSInvoiceLocks").doc(invoiceId);
    const orderCode = this.makeOrderCode();
    const newOrderRef = this.db.collection("PayOSPaymentOrders").doc(String(orderCode));

    return this.db.runTransaction(async (tx) => {
      const invoiceSnap = await tx.get(invoiceRef);
      if (!invoiceSnap.exists) throw operationError(404, "INVOICE_NOT_FOUND", "Không tìm thấy hóa đơn.");
      const invoice = invoiceSnap.data();
      if (invoice.tenant_user_id !== tenantUser.userDocumentId || invoice.tenant_id == null) {
        throw operationError(404, "INVOICE_NOT_FOUND", "Không tìm thấy hóa đơn của tài khoản này.");
      }
      if (invoice.invoice_status === "CANCELLED") {
        throw operationError(409, "INVOICE_CANCELLED", "Hóa đơn đã hủy, không thể thanh toán.");
      }
      const total = invoice.total_amount;
      const paid = invoice.paid_amount;
      const remaining = invoice.remaining_amount;
      if (!Number.isSafeInteger(total) || !Number.isSafeInteger(paid) ||
          !Number.isSafeInteger(remaining) || total <= 0 || paid < 0 || remaining <= 0 || paid + remaining !== total ||
          !["UNPAID", "PARTIALLY_PAID", "OVERDUE"].includes(invoice.invoice_status)) {
        throw operationError(409, "INVOICE_BALANCE_INVALID", "Số dư hóa đơn không hợp lệ hoặc đã được thanh toán.");
      }

      const ownerId = invoice.owner_id;
      if (typeof ownerId !== "string" || !ownerId || ownerId.includes("/")) {
        throw operationError(409, "INVOICE_OWNER_INVALID", "Chủ sở hữu hóa đơn không hợp lệ.");
      }
      const channelRef = this.db.collection("OwnerPayOSChannels").doc(ownerId);
      const rateKey = createHash("sha256").update(`${ownerId}:${tenantUser.userDocumentId}`).digest("hex");
      const rateRef = this.db.collection("PayOSRateLimits").doc(rateKey);
      const [channelSnap, lockSnap, rateSnap, candidateSnap] = await Promise.all([
        tx.get(channelRef), tx.get(lockRef), tx.get(rateRef), tx.get(newOrderRef),
      ]);
      const channel = channelSnap.data();
      if (!channelSnap.exists || channel?.owner_id !== ownerId || channel?.enabled !== true ||
          channel?.connection_status !== "CONNECTED" || !channel?.encrypted_credentials) {
        throw operationError(409, "PAYOS_UNAVAILABLE", "Chủ nhà chưa bật thanh toán online.");
      }

      const lock = lockSnap.data();
      const currentTime = this.now();
      const rate = rateSnap.data();
      const start = rate?.window_started_at?.toMillis?.() ?? 0;
      const count = start > currentTime - 60_000 ? (rate.count || 0) : 0;
      if (count >= rateLimit) {
        throw operationError(429, "PAYOS_RATE_LIMITED", "Bạn đã tạo quá nhiều yêu cầu thanh toán. Hãy thử lại sau.");
      }
      const updatedRate = {
        window_started_at: start > currentTime - 60_000 ? rate.window_started_at : Timestamp.fromMillis(currentTime),
        count: count + 1, updated_at: FieldValue.serverTimestamp(),
      };
      if (lockSnap.exists && lock?.status === "RECONCILIATION_REQUIRED") {
        throw operationError(409, "PAYOS_RECONCILIATION_REQUIRED", "Giao dịch trước cần được đối soát trước khi tạo yêu cầu thanh toán mới.");
      }
      if (lockSnap.exists && ACTIVE_ORDER_STATES.has(lock?.status)) {
        const activeRef = this.db.collection("PayOSPaymentOrders").doc(String(lock.order_code));
        const activeSnap = await tx.get(activeRef);
        const active = activeSnap.data();
        if (!activeSnap.exists || active?.invoice_id !== invoiceId || active?.tenant_user_id !== tenantUser.userDocumentId) {
          throw operationError(409, "PAYOS_ORDER_LOCK_INVALID", "Đơn thanh toán đang cần được đối soát.");
        }
        tx.set(rateRef, updatedRate);
        return { reused: true, invoiceId, order: active };
      }

      if (candidateSnap.exists) throw operationError(409, "PAYOS_ORDER_COLLISION", "Không thể cấp mã thanh toán; hãy thử lại.");

      const now = FieldValue.serverTimestamp();
      tx.create(newOrderRef, {
        order_code: orderCode, owner_id: ownerId, invoice_id: invoiceId,
        tenant_id: invoice.tenant_id, tenant_user_id: invoice.tenant_user_id,
        contract_id: invoice.contract_id, room_id: invoice.room_id,
        amount: remaining, currency: "VND", status: "CREATING",
        encrypted_credentials_snapshot: channel.encrypted_credentials,
        created_at: now, updated_at: now,
      });
      tx.set(lockRef, { invoice_id: invoiceId, owner_id: ownerId, order_code: orderCode,
        status: "CREATING", updated_at: now });
      tx.set(rateRef, updatedRate);
      return { reused: false, invoiceId, ownerId, orderCode, amount: remaining,
        tenantUserId: invoice.tenant_user_id, credentialEnvelope: channel.encrypted_credentials };
    });
  }

  async completeCheckout({ orderCode, providerResponse }) {
    const orderRef = this.db.collection("PayOSPaymentOrders").doc(String(orderCode));
    const lockRef = this.db.collection("PayOSInvoiceLocks");
    return this.db.runTransaction(async (tx) => {
      const orderSnap = await tx.get(orderRef);
      if (!orderSnap.exists) throw operationError(404, "PAYOS_ORDER_NOT_FOUND", "Không tìm thấy yêu cầu thanh toán.");
      const order = orderSnap.data();
      const lockSnap = await tx.get(lockRef.doc(order.invoice_id));
      const lock = lockSnap.data();
      if (lock?.order_code !== orderCode || lock?.owner_id !== order.owner_id) {
        throw operationError(409, "PAYOS_ORDER_LOCK_CHANGED", "Trạng thái yêu cầu thanh toán đã thay đổi.");
      }
      if (providerResponse.orderCode !== orderCode || providerResponse.amount !== order.amount ||
          typeof providerResponse.checkoutUrl !== "string" || typeof providerResponse.qrCode !== "string") {
        throw operationError(502, "PAYOS_RESPONSE_MISMATCH", "PayOS trả về thông tin đơn hàng không khớp.");
      }
      const now = FieldValue.serverTimestamp();
      tx.update(orderRef, { status: "PENDING", checkout_url: providerResponse.checkoutUrl,
        qr_code: providerResponse.qrCode, payment_link_id: providerResponse.paymentLinkId,
        expires_at: providerResponse.expiredAt ? Timestamp.fromMillis(providerResponse.expiredAt * 1000) : null,
        updated_at: now });
      tx.update(lockRef.doc(order.invoice_id), { status: "PENDING", updated_at: now });
      return { ...order, status: "PENDING", checkout_url: providerResponse.checkoutUrl,
        qr_code: providerResponse.qrCode, payment_link_id: providerResponse.paymentLinkId };
    });
  }

  async markCreateUncertain(orderCode) {
    const orderRef = this.db.collection("PayOSPaymentOrders").doc(String(orderCode));
    await this.db.runTransaction(async (tx) => {
      const snap = await tx.get(orderRef);
      if (!snap.exists) return;
      const order = snap.data();
      if (order.status !== "CREATING") return;
      const now = FieldValue.serverTimestamp();
      tx.update(orderRef, { status: "CREATE_UNCERTAIN", updated_at: now });
      tx.update(this.db.collection("PayOSInvoiceLocks").doc(order.invoice_id),
        { status: "CREATE_UNCERTAIN", updated_at: now });
    });
  }

  async failBeforeProviderCreate(orderCode, reason = "LOCAL_PROVIDER_SETUP_FAILED") {
    const orderRef = this.db.collection("PayOSPaymentOrders").doc(String(orderCode));
    await this.db.runTransaction(async (tx) => {
      const snap = await tx.get(orderRef);
      if (!snap.exists) return;
      const order = snap.data();
      if (order.status !== "CREATING") return;
      const lockRef = this.db.collection("PayOSInvoiceLocks").doc(order.invoice_id);
      const lockSnap = await tx.get(lockRef);
      if (lockSnap.data()?.order_code !== orderCode || lockSnap.data()?.owner_id !== order.owner_id) return;
      const now = FieldValue.serverTimestamp();
      tx.update(orderRef, { status: "FAILED", failure_reason: reason, updated_at: now });
      tx.update(lockRef, { status: "CLOSED", updated_at: now });
    });
  }

  async getOrder(orderCode) {
    const snap = await this.db.collection("PayOSPaymentOrders").doc(String(orderCode)).get();
    return snap.exists ? snap.data() : null;
  }

  async getActiveOrderForTenant(invoiceId, tenantUserId) {
    return this.getOrderForTenant(invoiceId, tenantUserId, { activeOnly: true });
  }

  async getOrderForTenant(invoiceId, tenantUserId, { activeOnly = false } = {}) {
    const lock = await this.db.collection("PayOSInvoiceLocks").doc(invoiceId).get();
    const value = lock.data();
    if (!lock.exists || (activeOnly && !ACTIVE_ORDER_STATES.has(value?.status)) || !Number.isSafeInteger(value?.order_code)) return null;
    const order = await this.getOrder(value.order_code);
    if (!order || order.invoice_id !== invoiceId || order.tenant_user_id !== tenantUserId) return null;
    return order;
  }

  async consumePersistentRateLimit(scope, { limit = 30, windowMs = 60_000 } = {}) {
    const id = createHash("sha256").update(scope).digest("hex");
    const ref = this.db.collection("PayOSRateLimits").doc(`read-${id}`);
    return this.db.runTransaction(async (tx) => {
      const snapshot = await tx.get(ref);
      const current = snapshot.data();
      const currentTime = this.now();
      const startedAt = current?.window_started_at?.toMillis?.() ?? 0;
      const count = startedAt > currentTime - windowMs ? current.count || 0 : 0;
      if (count >= limit) {
        throw operationError(429, "PAYOS_RATE_LIMITED", "Bạn đã thực hiện quá nhiều yêu cầu thanh toán. Hãy thử lại sau.");
      }
      tx.set(ref, { window_started_at: startedAt > currentTime - windowMs
        ? current.window_started_at : Timestamp.fromMillis(currentTime), count: count + 1,
      updated_at: FieldValue.serverTimestamp() });
      return true;
    });
  }

  async getActiveOrderForOwner(invoiceId, ownerId) {
    const lock = await this.db.collection("PayOSInvoiceLocks").doc(invoiceId).get();
    const value = lock.data();
    if (!lock.exists || !ACTIVE_ORDER_STATES.has(value?.status) || !Number.isSafeInteger(value?.order_code)) return null;
    const order = await this.getOrder(value.order_code);
    return order && order.invoice_id === invoiceId && order.owner_id === ownerId ? order : null;
  }

  async closeCancelledOrder(orderCode, providerStatus) {
    const orderRef = this.db.collection("PayOSPaymentOrders").doc(String(orderCode));
    return this.db.runTransaction(async (tx) => {
      const snap = await tx.get(orderRef);
      if (!snap.exists) return false;
      const order = snap.data();
      const lockRef = this.db.collection("PayOSInvoiceLocks").doc(order.invoice_id);
      const lockSnap = await tx.get(lockRef);
      if (lockSnap.data()?.order_code !== orderCode || lockSnap.data()?.owner_id !== order.owner_id) {
        throw operationError(409, "PAYOS_ORDER_LOCK_CHANGED", "Yêu cầu thanh toán đã thay đổi.");
      }
      if (!["CANCELLED", "EXPIRED", "FAILED"].includes(providerStatus)) return false;
      tx.update(orderRef, { status: providerStatus, updated_at: FieldValue.serverTimestamp() });
      tx.update(lockRef, { status: "CLOSED", updated_at: FieldValue.serverTimestamp() });
      return true;
    });
  }

  async applyProviderSnapshot({ orderCode, providerLink }) {
    const orderRef = this.db.collection("PayOSPaymentOrders").doc(String(orderCode));
    const orderSnapshot = await orderRef.get();
    if (!orderSnapshot.exists) return { accepted: false, reason: "ORDER_NOT_FOUND" };
    const initialOrder = orderSnapshot.data();
    const invoiceRef = this.db.collection("Invoices").doc(initialOrder.invoice_id);
    const summaryRef = this.db.collection("ContractBillingSummaries").doc(initialOrder.contract_id);
    const lockRef = this.db.collection("PayOSInvoiceLocks").doc(initialOrder.invoice_id);
    const providerTransactions = Array.isArray(providerLink.transactions) ? providerLink.transactions : [];
    if (providerTransactions.length > 100) {
      throw operationError(409, "PAYOS_TRANSACTIONS_TOO_MANY", "Đơn thanh toán có quá nhiều giao dịch cần đối soát.");
    }
    const normalized = providerTransactions.map((entry) => ({
      reference: entry?.reference,
      amount: entry?.amount,
      transactionDateTime: entry?.transactionDateTime,
    }));
    if (normalized.some((entry) => typeof entry.reference !== "string" || !entry.reference ||
        entry.reference.length > 200 || !Number.isSafeInteger(entry.amount) || entry.amount <= 0)) {
      throw operationError(502, "PAYOS_PROVIDER_TRANSACTION_INVALID", "Dữ liệu giao dịch từ payOS không hợp lệ.");
    }
    const providerPaid = providerLink.amountPaid;
    const providerRemaining = providerLink.amountRemaining;
    const transactionsTotal = normalized.reduce((sum, entry) => sum + entry.amount, 0);
    if (!Number.isSafeInteger(providerPaid) || providerPaid < 0 ||
        !Number.isSafeInteger(providerRemaining) || providerRemaining < 0 ||
        !Number.isSafeInteger(transactionsTotal)) {
      throw operationError(409, "PAYOS_PROVIDER_TOTAL_INVALID", "payOS trả về số tiền không hợp lệ; cần đối soát.");
    }
    const providerTotalsMatch = transactionsTotal === providerPaid &&
      !(providerLink.status === "PAID" && providerRemaining !== 0);
    const paymentRefs = normalized.map((entry) => this.db.collection("PaymentTransactions")
      .doc(`PAYOS_${createHash("sha256").update(`${orderCode}:${entry.reference}`).digest("hex")}`));
    const ownerMappingRef = this.db.collection("AuthUidMappings").doc(initialOrder.owner_id);
    const reconciliationNoticeRef = this.db.collection("Notifications")
      .doc(`PAYOS_ORDER_${orderCode}_RECONCILIATION_REQUIRED`);

    return this.db.runTransaction(async (tx) => {
      const [orderSnap, invoiceSnap, summarySnap, lockSnap, ownerMappingSnap,
        paymentSnaps, reconciliationNoticeSnap] = await Promise.all([
        tx.get(orderRef), tx.get(invoiceRef), tx.get(summaryRef), tx.get(lockRef),
        tx.get(ownerMappingRef), Promise.all(paymentRefs.map((ref) => tx.get(ref))),
        tx.get(reconciliationNoticeRef),
      ]);
      if (!orderSnap.exists || !invoiceSnap.exists) {
        return { accepted: false, reason: "ORDER_OR_INVOICE_MISSING" };
      }
      const order = orderSnap.data();
      const invoice = invoiceSnap.data();
      const lock = lockSnap.data();
      if (order.order_code !== orderCode || order.invoice_id !== invoiceRef.id ||
          providerLink.orderCode !== orderCode || providerLink.amount !== order.amount ||
          order.owner_id !== invoice.owner_id || order.tenant_id !== invoice.tenant_id ||
          order.contract_id !== invoice.contract_id || order.tenant_user_id !== invoice.tenant_user_id ||
          lock?.order_code !== orderCode || lock?.owner_id !== order.owner_id) {
        throw operationError(409, "PAYOS_ORDER_BINDING_INVALID", "Đơn payOS không còn khớp với hóa đơn.");
      }

      let paid = invoice.paid_amount;
      let remaining = invoice.remaining_amount;
      const total = invoice.total_amount;
      const balanceValid = Number.isSafeInteger(total) && Number.isSafeInteger(paid) &&
        Number.isSafeInteger(remaining) && total > 0 && paid >= 0 && remaining >= 0 && paid + remaining === total;
      if (!balanceValid) throw operationError(409, "INVOICE_BALANCE_INVALID", "Số dư hóa đơn cần được đối soát.");

      let summary = summarySnap.data();
      let hasAllocatedPayment = false;
      let hasUnallocatedPayment = !providerTotalsMatch;
      const toCreate = [];
      const paymentNotifications = [];
      for (let index = 0; index < normalized.length; index += 1) {
        const transaction = normalized[index];
        if (paymentSnaps[index].exists) {
          if (paymentSnaps[index].data()?.transaction_status === "SUCCESS_UNALLOCATED") {
            hasUnallocatedPayment = true;
          }
          continue;
        }
        const canAllocate = providerTotalsMatch && invoice.invoice_status !== "CANCELLED" && remaining > 0 && transaction.amount <= remaining;
        const status = canAllocate ? "SUCCESS" : "SUCCESS_UNALLOCATED";
        const transactionId = paymentRefs[index].id;
        toCreate.push({ ref: paymentRefs[index], value: {
          transaction_id: transactionId, invoice_id: invoiceRef.id,
          contract_id: order.contract_id, tenant_id: order.tenant_id,
          tenant_user_id: order.tenant_user_id, owner_id: order.owner_id,
          property_id: invoice.property_id, room_id: invoice.room_id,
          billing_period: invoice.billing_period, amount: transaction.amount,
          payment_method: "PAYOS", transaction_status: status,
          confirmed_by: "PAYOS_PROVIDER", provider: "payOS",
          provider_order_code: orderCode, provider_payment_link_id: order.payment_link_id || providerLink.id || null,
          provider_reference: transaction.reference,
          created_at: FieldValue.serverTimestamp(),
          paid_at: parseProviderDate(transaction.transactionDateTime),
          needs_reconciliation: !canAllocate,
        } });
        if (canAllocate) {
          paid += transaction.amount;
          remaining -= transaction.amount;
          hasAllocatedPayment = true;
          if (typeof order.tenant_user_id === "string" && order.tenant_user_id) {
            paymentNotifications.push({ transactionId, recipientId: order.tenant_user_id,
              role: "TENANT", type: "INVOICE_PAYMENT_RECEIVED", unallocated: false });
          }
          const ownerUserId = ownerMappingSnap.data()?.user_document_id;
          if (typeof ownerUserId === "string" && ownerUserId) {
            paymentNotifications.push({ transactionId, recipientId: ownerUserId,
              role: "OWNER", type: "INVOICE_PAYMENT_RECEIVED", unallocated: false });
          }
        } else {
          hasUnallocatedPayment = true;
          const ownerUserId = ownerMappingSnap.data()?.user_document_id;
          if (typeof ownerUserId === "string" && ownerUserId) {
            paymentNotifications.push({ transactionId, recipientId: ownerUserId,
              role: "OWNER", type: "PAYMENT_RECONCILIATION_REQUIRED", unallocated: true });
          }
        }
      }

      if (hasAllocatedPayment) {
        if (!summarySnap.exists || summary?.initialized !== true || summary?.schema_version !== 2 ||
            summary?.owner_id !== order.owner_id || summary?.contract_id !== order.contract_id ||
            !Number.isSafeInteger(summary?.unpaid_invoice_count) || summary.unpaid_invoice_count < 0) {
          throw operationError(409, "BILLING_SUMMARY_INVALID", "Sổ hóa đơn chưa được xác minh; giao dịch cần đối soát.");
        }
        tx.update(invoiceRef, {
          paid_amount: paid, remaining_amount: remaining,
          invoice_status: remaining === 0 ? "PAID" : "PARTIALLY_PAID",
          last_payment_transaction_id: toCreate.filter((row) => row.value.transaction_status === "SUCCESS").at(-1)?.value.transaction_id,
          updated_at: FieldValue.serverTimestamp(),
        });
        if (remaining === 0 && invoice.remaining_amount > 0) {
          tx.update(summaryRef, { unpaid_invoice_count: summary.unpaid_invoice_count - 1,
            updated_at: FieldValue.serverTimestamp(), last_operation_type: "PAYMENT_RECORDED",
            last_operation_id: String(orderCode), last_invoice_id: invoiceRef.id });
        }
      }
      for (const row of toCreate) tx.create(row.ref, row.value);
      for (const notification of paymentNotifications) {
        const ref = this.db.collection("Notifications").doc(`${notification.transactionId}_${notification.role}`);
        tx.create(ref, {
          notification_id: ref.id, notification_type: notification.type,
          recipient_user_id: notification.recipientId, recipient_role: notification.role,
          owner_id: order.owner_id, tenant_id: order.tenant_id, invoice_id: invoiceRef.id,
          payment_transaction_id: notification.transactionId,
          title: notification.unallocated ? "Khoản tiền cần đối soát" : "Đã nhận thanh toán online",
          body: notification.unallocated
            ? "payOS đã báo nhận tiền nhưng hóa đơn không còn số dư tương ứng. Vui lòng đối soát; hệ thống chưa tự hoàn tiền."
            : "Hóa đơn đã được cập nhật theo giao dịch payOS.",
          is_read: false, read_at: null, created_at: FieldValue.serverTimestamp(),
        });
      }
      const reconciliationOwnerId = ownerMappingSnap.data()?.user_document_id;
      if (!providerTotalsMatch && !reconciliationNoticeSnap.exists &&
          typeof reconciliationOwnerId === "string" && reconciliationOwnerId) {
        tx.create(reconciliationNoticeRef, {
          notification_id: reconciliationNoticeRef.id,
          notification_type: "PAYMENT_RECONCILIATION_REQUIRED",
          recipient_user_id: reconciliationOwnerId, recipient_role: "OWNER",
          owner_id: order.owner_id, tenant_id: order.tenant_id, invoice_id: invoiceRef.id,
          title: "Khoản thanh toán cần đối soát",
          body: "Số liệu tổng hợp từ payOS không khớp danh sách giao dịch. Hóa đơn chưa được tự động cập nhật.",
          is_read: false, read_at: null, created_at: FieldValue.serverTimestamp(),
        });
      }

      const providerStatus = String(providerLink.status || "PENDING").toUpperCase();
      const reconciledStatus = hasUnallocatedPayment || (providerStatus === "PAID" && remaining > 0)
        ? "RECONCILIATION_REQUIRED"
        : providerStatus === "PAID" ? "PAID" : providerStatus;
      tx.update(orderRef, { status: reconciledStatus,
        reconciliation_reason: hasUnallocatedPayment ? "PAYMENT_REQUIRES_REVIEW" : null,
        provider_amount_paid: providerPaid,
        provider_amount_remaining: providerRemaining,
        updated_at: FieldValue.serverTimestamp() });
      const stillActive = ["PENDING", "PROCESSING", "UNDERPAID", "CREATING", "CREATE_UNCERTAIN"].includes(providerStatus) && !hasUnallocatedPayment;
      const lockStatus = hasUnallocatedPayment ? "RECONCILIATION_REQUIRED" : stillActive ? providerStatus : "CLOSED";
      tx.update(lockRef, { status: lockStatus, updated_at: FieldValue.serverTimestamp() });
      return { accepted: true, status: reconciledStatus, paidAmount: paid,
        remainingAmount: remaining, newTransactions: toCreate.length, needsReconciliation: hasUnallocatedPayment };
    });
  }
}

function safeText(value, max) {
  if (typeof value !== "string") return null;
  return value.trim().slice(0, max) || null;
}

function safeFailureCode(value) {
  if ((typeof value === "string" || typeof value === "number") &&
      /^[A-Za-z0-9_-]{1,48}$/.test(String(value))) return String(value);
  return "UNKNOWN";
}

function parseProviderDate(value) {
  if (typeof value !== "string") return FieldValue.serverTimestamp();
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? FieldValue.serverTimestamp() : Timestamp.fromDate(date);
}

function operationError(status, code, message) {
  const error = new Error(message); error.status = status; error.code = code; return error;
}

module.exports = { PayosRepository, ACTIVE_ORDER_STATES };
