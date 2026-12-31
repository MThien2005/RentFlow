"use strict";

const { randomUUID, timingSafeEqual } = require("node:crypto");
const {
  decryptPayosCredentials, encryptPayosCredentials, verifyPayosWebhookSignature,
} = require("./payos-crypto");
const { createPayosClient, requirePayosCheckoutUrl, requireHttpsReturnUrl } = require("./payos-provider");

class PayosService {
  constructor(repository, { env = process.env, providerFactory = createPayosClient, clock = Date.now } = {}) {
    this.repository = repository;
    this.env = env;
    this.providerFactory = providerFactory;
    this.clock = clock;
  }

  async getOwnerChannel(user) {
    requireOwner(user);
    const channel = await this.repository.getOwnerChannel(user.ownerId);
    return safeChannel(channel);
  }

  getRuntimeConfigurationStatus() {
    let encryptionKeyringAvailable = false;
    let webhookCallbackConfigured = false;
    let returnUrlConfigured = false;
    let cancelUrlConfigured = false;
    try {
      const keyring = this._keyring();
      encryptionKeyringAvailable = keyring.getKey(keyring.activeKeyId) !== null;
    } catch (_) { /* report only a boolean; never expose secret/config values */ }
    try { this._webhookUrl("configuration-check"); webhookCallbackConfigured = true; }
    catch (_) { /* see above */ }
    try { requireHttpsReturnUrl(this.env.PAYOS_RETURN_URL); returnUrlConfigured = true; }
    catch (_) { /* see above */ }
    try { requireHttpsReturnUrl(this.env.PAYOS_CANCEL_URL); cancelUrlConfigured = true; }
    catch (_) { /* see above */ }
    return { encryptionKeyringAvailable, webhookCallbackConfigured,
      returnUrlConfigured, cancelUrlConfigured };
  }

  async connectOwnerChannel(user, credentials, { requestId = null } = {}) {
    requireOwner(user);
    await this.repository.consumePersistentRateLimit(`channel-connect:${user.ownerId}`, {
      limit: 5,
      windowMs: 60_000,
    });
    const keyring = this._keyring();
    const webhookUrl = this._webhookUrl(user.ownerId);
    let envelope;
    try {
      envelope = encryptPayosCredentials(credentials, keyring.getKey(keyring.activeKeyId), keyring.activeKeyId, user.ownerId);
    } catch (_) {
      throw apiError(400, "PAYOS_CREDENTIALS_INVALID", "Client ID, API Key hoặc Checksum Key không hợp lệ.");
    }
    let verificationId;
    const current = await this.repository.getOwnerChannel(user.ownerId);
    if (current?.pending_verification_id && current?.pending_encrypted_credentials) {
      let pendingCredentials;
      try {
        pendingCredentials = this._decrypt(keyring, current.pending_encrypted_credentials, user.ownerId);
      } catch (_) {
        throw apiError(409, "PAYOS_CONNECTION_IN_PROGRESS", "Đang có một yêu cầu xác minh payOS cần được xử lý.");
      }
      if (!sameCredentials(pendingCredentials, credentials)) {
        throw apiError(409, "PAYOS_CONNECTION_IN_PROGRESS", "Đang có một yêu cầu xác minh payOS khác.");
      }
      verificationId = current.pending_verification_id;
    } else {
      verificationId = randomUUID();
      await this.repository.beginOwnerChannelVerification({ ownerId: user.ownerId,
        verificationId, credentialEnvelope: envelope, actorUid: user.firebaseUid });
    }
    let providerConfirmed = false;
    let stage = "create_provider_client";
    let details;
    try {
      const client = this.providerFactory(credentials, { timeout: 12_000 });
      stage = "confirm_webhook";
      details = await client.webhooks.confirm(webhookUrl);
      providerConfirmed = true;
      stage = "validate_provider_response";
      if (!details || typeof details.accountName !== "string" || typeof details.accountNumber !== "string") {
        throw apiError(502, "PAYOS_CONNECTION_RESPONSE_INVALID", "PayOS trả về thông tin kết nối không hợp lệ.");
      }
      stage = "finalize_channel";
      const saved = await this.repository.completeOwnerChannelVerification({ ownerId: user.ownerId,
        verificationId, accountDetails: details, actorUid: user.firebaseUid });
      return safeChannel(saved);
    } catch (error) {
      const diagnostics = safePayosSdkDiagnostics(error);
      process.stderr.write(`${JSON.stringify({ severity: "ERROR", event: "payos_channel_confirmation_failed",
        requestId, sdkError: diagnostics.name, sdkHttpStatus: diagnostics.httpStatus,
        sdkErrorCode: diagnostics.code, providerConfirmed, stage })}\n`);
      if (!providerConfirmed) {
        try {
          await this.repository.failOwnerChannelVerification({ ownerId: user.ownerId,
            verificationId, actorUid: user.firebaseUid, failureCode: diagnostics.code });
        } catch (cleanupError) {
          process.stderr.write(`${JSON.stringify({ severity: "ERROR", event: "payos_channel_verification_cleanup_failed",
            requestId, code: safeDiagnosticCode(cleanupError?.code) })}\n`);
        }
      }
      if (Number.isInteger(error.status)) throw error;
      throw apiError(502, "PAYOS_CONNECTION_FAILED", providerConfirmed
        ? "PayOS đã phản hồi nhưng chưa lưu được trạng thái xác minh. Hãy thử kết nối lại bằng cùng thông tin."
        : "PayOS chưa xác nhận kết nối. Kiểm tra thông tin và URL webhook.");
    }
  }

  async setOwnerChannelEnabled(user, enabled) {
    requireOwner(user);
    if (typeof enabled !== "boolean") throw apiError(400, "PAYOS_ENABLED_INVALID", "Trạng thái thanh toán không hợp lệ.");
    return safeChannel(await this.repository.setOwnerChannelEnabled({ ownerId: user.ownerId,
      enabled, actorUid: user.firebaseUid }));
  }

  async disconnectOwnerChannel(user) {
    requireOwner(user);
    await this.repository.disconnectOwnerChannel({ ownerId: user.ownerId, actorUid: user.firebaseUid });
    return { connected: false, enabled: false };
  }

  async cancelInvoiceCheckout(user, invoiceId) {
    requireOwner(user);
    assertId(invoiceId, "invoiceId");
    await this.repository.consumePersistentRateLimit(`checkout-cancel:${user.ownerId}:${invoiceId}`, {
      limit: 10,
      windowMs: 60_000,
    });
    const order = await this.repository.getActiveOrderForOwner(invoiceId, user.ownerId);
    if (!order) return { status: "NO_ACTIVE_ORDER" };
    const credentials = this._decrypt(this._keyring(), order.encrypted_credentials_snapshot, order.owner_id);
    const client = this.providerFactory(credentials, { timeout: 12_000 });
    try {
      await client.paymentRequests.cancel(order.order_code, "Owner hủy yêu cầu thanh toán RentFlow");
      const providerLink = await client.paymentRequests.get(order.order_code);
      if (providerLink.status === "PAID" || (Array.isArray(providerLink.transactions) && providerLink.transactions.length > 0)) {
        return this._reconcile(order.order_code, user.ownerId, client, providerLink);
      }
      const closed = await this.repository.closeCancelledOrder(order.order_code, providerLink.status);
      if (!closed) throw apiError(409, "PAYOS_CANCEL_UNCONFIRMED", "PayOS chưa xác nhận hủy link; hóa đơn vẫn đang được khóa.");
      return { status: "CANCELLED" };
    } catch (error) {
      if (Number.isInteger(error.status)) throw error;
      throw apiError(503, "PAYOS_CANCEL_UNCONFIRMED", "Chưa xác minh được việc hủy link từ payOS. Hóa đơn vẫn được bảo vệ khỏi ghi nhận đồng thời.");
    }
  }

  async createCheckout(user, invoiceId) {
    requireTenant(user);
    assertId(invoiceId, "invoiceId");
    // Validate host keyring before reserving an invoice. Missing hosting
    // configuration must never leave an invoice lock in CREATING state.
    const keyring = this._keyring();
    const returnUrl = requireHttpsReturnUrl(this.env.PAYOS_RETURN_URL);
    const cancelUrl = requireHttpsReturnUrl(this.env.PAYOS_CANCEL_URL);
    const reservation = await this.repository.reserveCheckout({ invoiceId, tenantUser: user });
    const envelope = reservation.credentialEnvelope || reservation.order?.encrypted_credentials_snapshot;
    const order = reservation.order;
    const orderCode = reservation.orderCode || order?.order_code;
    const ownerId = reservation.ownerId || order?.owner_id;

    if (reservation.reused) {
      let client;
      try {
        const credentials = this._decrypt(keyring, envelope, ownerId);
        client = this.providerFactory(credentials, { timeout: 12_000 });
      } catch (_) {
        throw apiError(503, "PAYOS_ORDER_RECONCILIATION_REQUIRED", "Không thể xác minh yêu cầu payOS trước đó; hóa đơn vẫn được khóa để đối soát.");
      }
      if (order.checkout_url && ["PENDING", "PROCESSING", "UNDERPAID"].includes(order.status)) {
        return checkoutResponse(order);
      }
      // A prior provider create may have timed out after payOS accepted it.
      // Resolve using the same orderCode; never create another order blindly.
      try {
        const providerLink = await client.paymentRequests.get(orderCode);
        if (providerLink.checkoutUrl && providerLink.orderCode === orderCode && providerLink.amount === order.amount) {
          const recovered = await this.repository.completeCheckout({ orderCode,
            providerResponse: { ...providerLink, checkoutUrl: requirePayosCheckoutUrl(providerLink.checkoutUrl) } });
          return checkoutResponse(recovered);
        }
        const reconciled = await this._reconcile(orderCode, ownerId, client, providerLink);
        return { orderCode, status: reconciled.status, paidAmount: reconciled.paidAmount,
          remainingAmount: reconciled.remainingAmount, checkoutUrl: null, qrCode: null };
      } catch (_) {
        throw apiError(409, "PAYOS_ORDER_RECONCILIATION_REQUIRED", "Yêu cầu trước chưa xác định được kết quả. Hệ thống giữ nguyên mã đơn và không tạo link khác.");
      }
    }

    const expiresAt = Math.floor(this.clock() / 1000) + 15 * 60;
    let providerRequestStarted = false;
    try {
      const credentials = this._decrypt(keyring, envelope, ownerId);
      const client = this.providerFactory(credentials, { timeout: 12_000 });
      providerRequestStarted = true;
      const created = await client.paymentRequests.create({
        orderCode,
        amount: reservation.amount,
        description: `RentFlow ${String(orderCode)}`,
        items: [{ name: `Hoa don ${String(orderCode)}`, quantity: 1, price: reservation.amount }],
        returnUrl,
        cancelUrl,
        expiredAt: expiresAt,
      });
      const checkoutUrl = requirePayosCheckoutUrl(created.checkoutUrl);
      if (created.orderCode !== orderCode || created.amount !== reservation.amount ||
          typeof created.qrCode !== "string" || typeof created.paymentLinkId !== "string") {
        throw apiError(502, "PAYOS_RESPONSE_MISMATCH", "Thông tin payment link không khớp hóa đơn.");
      }
      const saved = await this.repository.completeCheckout({ orderCode,
        providerResponse: { ...created, checkoutUrl } });
      return checkoutResponse(saved);
    } catch (error) {
      if (providerRequestStarted) await this.repository.markCreateUncertain(orderCode);
      else await this.repository.failBeforeProviderCreate(orderCode);
      if (Number.isInteger(error.status)) throw error;
      throw apiError(503, "PAYOS_CREATE_UNCERTAIN", "Chưa xác định được kết quả tạo payment link. Hãy kiểm tra trạng thái trước khi thử lại.");
    }
  }

  async getTenantPaymentStatus(user, invoiceId) {
    requireTenant(user);
    assertId(invoiceId, "invoiceId");
    const order = await this.repository.getOrderForTenant(invoiceId, user.userDocumentId);
    if (!order) return { status: "NO_ACTIVE_ORDER" };
    await this.repository.consumePersistentRateLimit(`status:${order.owner_id}:${user.userDocumentId}`);
    const keyring = this._keyring();
    const credentials = this._decrypt(keyring, order.encrypted_credentials_snapshot, order.owner_id);
    const client = this.providerFactory(credentials, { timeout: 12_000 });
    let providerLink;
    try { providerLink = await client.paymentRequests.get(order.order_code); }
    catch (_) { throw apiError(503, "PAYOS_STATUS_UNAVAILABLE", "Chưa kiểm tra được trạng thái từ payOS."); }
    const result = await this._reconcile(order.order_code, order.owner_id, client, providerLink);
    return { orderCode: order.order_code, status: result.status,
      paidAmount: result.paidAmount, remainingAmount: result.remainingAmount };
  }

  async receiveWebhook(ownerId, payload) {
    assertId(ownerId, "ownerId");
    if (!payload || payload.success !== true || !payload.data || typeof payload.data !== "object" ||
        !Number.isSafeInteger(payload.data.orderCode)) {
      throw apiError(400, "PAYOS_WEBHOOK_INVALID", "Webhook payOS không hợp lệ.");
    }
    const order = await this.repository.getOrder(payload.data.orderCode);
    const channel = order ? null : await this.repository.getOwnerChannel(ownerId);
    const pendingVerification = !order && channel?.pending_verification_id &&
      channel?.pending_encrypted_credentials;
    const envelope = order?.encrypted_credentials_snapshot ||
      (pendingVerification ? channel.pending_encrypted_credentials : channel?.encrypted_credentials);
    const expectedOwner = order?.owner_id || channel?.owner_id;
    if (!envelope || expectedOwner !== ownerId) throw apiError(404, "PAYOS_WEBHOOK_ORDER_NOT_FOUND", "Không tìm thấy giao dịch.");
    const keyring = this._keyring();
    const credentials = this._decrypt(keyring, envelope, ownerId);
    if (!verifyPayosWebhookSignature(payload.data, payload.signature, credentials.checksumKey)) {
      throw apiError(401, "PAYOS_WEBHOOK_SIGNATURE_INVALID", "Chữ ký webhook không hợp lệ.");
    }
    const client = this.providerFactory(credentials, { timeout: 12_000 });
    // Also use the official SDK verifier. Signature verification alone is not
    // proof of settlement; authoritative provider state is fetched below.
    try { await client.webhooks.verify(payload); }
    catch (_) { throw apiError(401, "PAYOS_WEBHOOK_SIGNATURE_INVALID", "Chữ ký webhook không hợp lệ."); }
    if (!order) {
      if (!pendingVerification) {
        throw apiError(404, "PAYOS_WEBHOOK_ORDER_NOT_FOUND", "Không tìm thấy giao dịch.");
      }
      await this.repository.markOwnerChannelVerificationWebhook({ ownerId,
        verificationId: channel.pending_verification_id });
      return { accepted: true, validationEvent: true };
    }
    let providerLink;
    try { providerLink = await client.paymentRequests.get(order.order_code); }
    catch (_) { throw apiError(503, "PAYOS_PROVIDER_STATUS_UNAVAILABLE", "Chưa xác minh được giao dịch từ payOS; webhook cần được gửi lại."); }
    if (providerLink.orderCode !== order.order_code || providerLink.amount !== order.amount) {
      throw apiError(409, "PAYOS_PROVIDER_ORDER_MISMATCH", "Giao dịch payOS không khớp payment order.");
    }
    return this._reconcile(order.order_code, ownerId, client, providerLink);
  }

  async _reconcile(orderCode, ownerId, _client, providerLink) {
    const order = await this.repository.getOrder(orderCode);
    if (!order || order.owner_id !== ownerId || providerLink.orderCode !== orderCode || providerLink.amount !== order.amount) {
      throw apiError(404, "PAYOS_ORDER_NOT_FOUND", "Không tìm thấy payment order.");
    }
    return this.repository.applyProviderSnapshot({ orderCode, providerLink });
  }

  _keyring() {
    const { loadPayosKeyring } = require("../config/payos-keyring");
    return loadPayosKeyring(this.env);
  }

  _decrypt(keyring, envelope, ownerId) {
    const key = keyring.getKey(envelope?.keyId);
    if (!key) throw apiError(503, "PAYOS_ENCRYPTION_KEY_UNAVAILABLE", "Không thể giải mã cấu hình payOS hiện tại.");
    try { return decryptPayosCredentials(envelope, key, ownerId); }
    catch (_) { throw apiError(503, "PAYOS_ENCRYPTED_CREDENTIALS_INVALID", "Cấu hình payOS cần được kiểm tra lại."); }
  }

  _webhookUrl(ownerId) {
    const base = requireHttpsReturnUrl(this.env.PAYOS_WEBHOOK_BASE_URL);
    const url = new URL(base);
    // WHATWG URL normalizes a bare origin to pathname "/". Accept that
    // canonical root path, but reject extra path/query/fragment so the
    // webhook is always registered at the exact Backend route below.
    if ((url.pathname !== "/" && url.pathname !== "") || url.search || url.hash) {
      throw apiError(503, "PAYOS_WEBHOOK_URL_INVALID", "Backend chưa cấu hình URL webhook hợp lệ.");
    }
    return `${url.origin}/api/payments/payos/webhooks/${encodeURIComponent(ownerId)}`;
  }
}

function requireOwner(user) {
  if (!user || user.role !== "OWNER" || user.ownerId !== user.firebaseUid) {
    throw apiError(403, "OWNER_REQUIRED", "Chỉ Owner mới được quản lý kênh thanh toán.");
  }
}
function requireTenant(user) {
  if (!user || user.role !== "TENANT" || typeof user.userDocumentId !== "string") {
    throw apiError(403, "TENANT_REQUIRED", "Chỉ Tenant đã xác thực mới được thanh toán hóa đơn.");
  }
}
function assertId(value, label) {
  if (typeof value !== "string" || !value || value.length > 150 || value.includes("/")) {
    throw apiError(400, "IDENTIFIER_INVALID", `${label} không hợp lệ.`);
  }
}
function safeChannel(channel) {
  if (!channel) return { connected: false, enabled: false, connectionStatus: "NOT_CONNECTED" };
  return { connected: channel.connection_status === "CONNECTED", enabled: channel.enabled === true,
    connectionStatus: channel.connection_status || "NOT_CONNECTED", accountName: channel.account_name || null,
    accountNumber: channel.account_number || null, bankName: channel.bank_name || null,
    updatedAt: channel.updated_at || null };
}
function sameCredentials(left, right) {
  return ["clientId", "apiKey", "checksumKey"].every((key) => {
    if (typeof left?.[key] !== "string" || typeof right?.[key] !== "string") return false;
    const a = Buffer.from(left[key]);
    const b = Buffer.from(right[key]);
    return a.length === b.length && timingSafeEqual(a, b);
  });
}
function safePayosSdkDiagnostics(error) {
  const message = typeof error?.message === "string" ? error.message : "";
  const rawCode = error?.code ?? message.match(/\(code:\s*([A-Za-z0-9_-]{1,48})\)/)?.[1] ?? null;
  const status = Number(error?.status ?? message.match(/HTTP\s+(\d{3})/)?.[1]);
  const safeName = typeof error?.name === "string" && /^[A-Za-z][A-Za-z0-9]{0,47}$/.test(error.name)
    ? error.name : "Error";
  return {
    name: safeName,
    httpStatus: Number.isInteger(status) && status >= 100 && status <= 599 ? status : null,
    code: safeDiagnosticCode(rawCode),
  };
}
function safeDiagnosticCode(value) {
  return (typeof value === "string" || typeof value === "number") &&
    /^[A-Za-z0-9_-]{1,48}$/.test(String(value)) ? String(value) : null;
}
function checkoutResponse(order) {
  return { orderCode: order.order_code, status: order.status,
    amount: order.amount, checkoutUrl: order.checkout_url, qrCode: order.qr_code,
    expiresAt: order.expires_at || null };
}
function apiError(status, code, message) {
  const error = new Error(message); error.status = status; error.code = code; return error;
}

module.exports = { PayosService };
