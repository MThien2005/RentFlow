"use strict";

const assert = require("node:assert/strict");
const { randomUUID } = require("node:crypto");
const { after, before, test } = require("node:test");
const express = require("express");

if (process.env.FIREBASE_PROJECT_ID !== "demo-rentflow" || !process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error("PayOS payment tests require the demo-rentflow Firestore emulator.");
}

const { auth, db } = require("../src/config/firebase");
const { PayosRepository } = require("../src/repositories/payos.repository");
const { PayosService } = require("../src/services/payos.service");
const { createPayosWebhookSignature } = require("../src/services/payos-crypto");
const { createPayosRoutes } = require("../src/routes/payos.routes");
const { BillingRepository } = require("../src/repositories/billing.repository");
const { BillingService } = require("../src/services/billing.service");
const { createBillingRoutes } = require("../src/routes/billing.routes");

const encryptionKey = Buffer.alloc(32, 0x63).toString("base64");
const env = {
  PAYOS_CREDENTIAL_ACTIVE_KEY_ID: "test-k1",
  PAYOS_CREDENTIAL_KEYRING_JSON: JSON.stringify({ "test-k1": encryptionKey }),
  PAYOS_WEBHOOK_BASE_URL: "https://rentflow.example",
  PAYOS_RETURN_URL: "https://rentflow.example/payment/return",
  PAYOS_CANCEL_URL: "https://rentflow.example/payment/cancel",
};
const ids = [];
let ownerId;
let tenantUserId;
let invoiceId;
let contractId;
let service;
let provider;
let ownerToken;
let tenantToken;
let httpServer;
let baseUrl;
let sequence = 170000000;

async function createBusinessAccount(key, role) {
  const email = `${key}-${Date.now()}-${Math.random().toString(16).slice(2)}@example.invalid`;
  const account = await auth.createUser({ email, password: "PayOS-test-only-42!", emailVerified: true });
  const userDocumentId = `user-${account.uid}`;
  const userId = `business-${account.uid}`;
  await db.collection("AuthUidMappings").doc(account.uid).set({ user_document_id: userDocumentId, user_id: userId });
  await db.collection("Users").doc(userDocumentId).set({ firebase_uid: account.uid, user_id: userId,
    role, account_status: "ACTIVE", full_name: key, email });
  const response = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`, {
    method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, password: "PayOS-test-only-42!", returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  const body = await response.json();
  ids.push(`AuthUidMappings/${account.uid}`, `Users/${userDocumentId}`);
  return { uid: account.uid, userDocumentId, token: body.idToken };
}

function makeProvider() {
  provider = {
    created: 0,
    failCreateOnce: false,
    links: new Map(),
    validationEvents: [],
    webhooks: {
      confirm: async (url) => {
        const data = {
          orderCode: 123,
          amount: 3000,
          description: "VQRIO123",
          accountNumber: "12345678",
          reference: "TF230204212323",
          transactionDateTime: "2023-02-04 18:25:00",
          currency: "VND",
          paymentLinkId: "payos-validation-probe",
          code: "00",
          desc: "Thành công",
        };
        const result = await service.receiveWebhook(ownerId, {
          success: true,
          data,
          signature: createPayosWebhookSignature(data, "synthetic-checksum-key-123456"),
        });
        provider.validationEvents.push(result);
        return { webhookUrl: url, accountName: "RentFlow Owner", accountNumber: "12345678", shortName: "TEST BANK" };
      },
      verify: async (payload) => payload,
    },
    paymentRequests: {
      create: async (request) => {
        provider.created += 1;
        if (provider.failCreateOnce) {
          provider.failCreateOnce = false;
          throw new Error("synthetic timeout after request was sent");
        }
        const link = { ...request, id: `provider-${request.orderCode}`, paymentLinkId: `provider-${request.orderCode}`,
          status: "PENDING", amountPaid: 0, amountRemaining: request.amount, transactions: [], checkoutUrl: "https://pay.payos.vn/web/test", qrCode: "000201010212" };
        provider.links.set(request.orderCode, link);
        return link;
      },
      get: async (orderCode) => {
        const link = provider.links.get(orderCode);
        if (!link) throw new Error("provider order not found");
        return link;
      },
      cancel: async (orderCode) => {
        const link = provider.links.get(orderCode);
        if (link) link.status = "CANCELLED";
      },
    },
  };
  return provider;
}

before(async () => {
  const ownerAccount = await createBusinessAccount("payos-owner", "OWNER");
  const tenantAccount = await createBusinessAccount("payos-tenant", "TENANT");
  ownerId = ownerAccount.uid;
  tenantUserId = tenantAccount.userDocumentId;
  ownerToken = ownerAccount.token;
  tenantToken = tenantAccount.token;
  invoiceId = `payos-invoice-${Date.now()}`;
  contractId = `payos-contract-${Date.now()}`;
  const tenantProfileId = `tenant-${tenantUserId}`;
  await db.collection("Tenants").doc(tenantProfileId).set({ tenant_id: tenantProfileId,
    owner_id: ownerId, user_id: tenantUserId, link_status: "LINKED" });
  await db.collection("Invoices").doc(invoiceId).set({
    invoice_id: invoiceId, owner_id: ownerId, tenant_id: "payos-tenant-profile",
    tenant_user_id: tenantUserId, contract_id: contractId, room_id: "payos-room",
    property_id: "payos-property", billing_period: "12/2026", invoice_status: "UNPAID",
    total_amount: 250000, paid_amount: 0, remaining_amount: 250000,
  });
  await db.collection("ContractBillingSummaries").doc(contractId).set({ contract_id: contractId,
    owner_id: ownerId, initialized: true, schema_version: 2, unpaid_invoice_count: 1 });
  ids.push(`Tenants/${tenantProfileId}`, `Invoices/${invoiceId}`, `ContractBillingSummaries/${contractId}`);
  const payos = makeProvider();
  service = new PayosService(new PayosRepository(db, { makeOrderCode: () => ++sequence }), {
    env, providerFactory: () => payos,
  });
  await service.connectOwnerChannel({ firebaseUid: ownerId, ownerId, role: "OWNER" }, {
    clientId: "synthetic-client-id-123", apiKey: "synthetic-api-key-123456",
    checksumKey: "synthetic-checksum-key-123456",
  });
  await service.setOwnerChannelEnabled({ firebaseUid: ownerId, ownerId, role: "OWNER" }, true);
  const { createAuthorizationMiddleware } = require("../src/middlewares/authorization.middleware");
  const { AuthService } = require("../src/services/auth.service");
  const { UserRepository } = require("../src/repositories/user.repository");
  const api = express();
  api.use(express.json());
  api.use("/api/payments", createPayosRoutes({
    authorization: createAuthorizationMiddleware(new AuthService(new UserRepository(db))),
    service,
  }));
  api.use("/api/billing", createBillingRoutes({
    authorization: createAuthorizationMiddleware(new AuthService(new UserRepository(db))),
    service: new BillingService(new BillingRepository(db, { summariesEnabled: true })),
  }));
  httpServer = api.listen(0);
  await new Promise((resolve) => httpServer.once("listening", resolve));
  baseUrl = `http://127.0.0.1:${httpServer.address().port}`;
});

after(async () => {
  if (httpServer) await new Promise((resolve) => httpServer.close(resolve));
  const invoiceIds = ids.filter((path) => path.startsWith("Invoices/")).map((path) => path.slice("Invoices/".length));
  for (const currentInvoiceId of invoiceIds) {
    const lock = await db.collection("PayOSInvoiceLocks").doc(currentInvoiceId).get();
    const orderCode = lock.data()?.order_code;
    await db.collection("PayOSInvoiceLocks").doc(currentInvoiceId).delete().catch(() => undefined);
    if (orderCode) await db.collection("PayOSPaymentOrders").doc(String(orderCode)).delete().catch(() => undefined);
    for (const collection of ["PaymentTransactions", "Notifications"]) {
      const documents = await db.collection(collection).where("invoice_id", "==", currentInvoiceId).get();
      for (const document of documents.docs) await document.ref.delete();
    }
  }
  for (const path of ids) {
    const [collection, id] = path.split("/");
    await db.collection(collection).doc(id).delete().catch(() => undefined);
  }
  for (const path of ids.filter((item) => item.startsWith("AuthUidMappings/"))) {
    await auth.deleteUser(path.slice("AuthUidMappings/".length)).catch(() => undefined);
  }
  if (ownerId) await db.collection("OwnerPayOSChannels").doc(ownerId).delete().catch(() => undefined);
});

test("Owner connects and enables payOS without exposing credentials; Tenant checkout is scoped and idempotently reconciled", async () => {
  const owner = { firebaseUid: ownerId, ownerId, role: "OWNER" };
  const tenant = { firebaseUid: `firebase-${tenantUserId}`, userDocumentId: tenantUserId, role: "TENANT" };
  const channel = await service.getOwnerChannel(owner);
  assert.equal(channel.connected, true);
  assert.equal(channel.enabled, true);
  assert.equal(JSON.stringify(channel).includes("synthetic-api-key"), false);

  const checkout = await service.createCheckout(tenant, invoiceId);
  assert.equal(checkout.amount, 250000);
  assert.equal(checkout.status, "PENDING");
  assert.equal(checkout.checkoutUrl, "https://pay.payos.vn/web/test");
  assert.equal(provider.created, 1);
  const wrongTenant = await service.getTenantPaymentStatus({ ...tenant, userDocumentId: "other-tenant", firebaseUid: "other" }, invoiceId);
  assert.equal(wrongTenant.status, "NO_ACTIVE_ORDER");

  const link = provider.links.get(checkout.orderCode);
  link.status = "PAID";
  link.amountPaid = 250000;
  link.amountRemaining = 0;
  link.transactions = [{ reference: "synthetic-payments-reference-1", amount: 250000,
    transactionDateTime: "2026-12-30 10:00:00" }];
  const webhookData = { orderCode: checkout.orderCode, amount: 250000, reference: "synthetic-payments-reference-1" };
  await assert.rejects(() => service.receiveWebhook(ownerId, { success: true, data: webhookData, signature: "0".repeat(64) }),
    (error) => error.code === "PAYOS_WEBHOOK_SIGNATURE_INVALID");
  const signature = createPayosWebhookSignature(webhookData, "synthetic-checksum-key-123456");
  const [webhookResult, statusResult] = await Promise.all([
    service.receiveWebhook(ownerId, { success: true, data: webhookData, signature }),
    service.getTenantPaymentStatus(tenant, invoiceId),
  ]);
  assert.equal(webhookResult.status, "PAID");
  assert.equal(statusResult.status, "PAID");
  // Webhook retry and status polling both observe the same provider reference.
  await service.receiveWebhook(ownerId, { success: true, data: webhookData, signature });

  const invoice = (await db.collection("Invoices").doc(invoiceId).get()).data();
  const summary = (await db.collection("ContractBillingSummaries").doc(contractId).get()).data();
  const payments = await db.collection("PaymentTransactions").where("invoice_id", "==", invoiceId).get();
  const notifications = await db.collection("Notifications").where("invoice_id", "==", invoiceId).get();
  assert.equal(invoice.invoice_status, "PAID");
  assert.equal(invoice.paid_amount, 250000);
  assert.equal(invoice.remaining_amount, 0);
  assert.equal(summary.unpaid_invoice_count, 0);
  assert.equal(payments.size, 1);
  assert.equal(notifications.size, 2);
});

test("channel confirmation webhook probe verifies pending credentials without creating financial records", async () => {
  assert.equal(provider.validationEvents.length, 1);
  assert.ok(provider.validationEvents.every((event) => event.validationEvent === true));
  const channel = await db.collection("OwnerPayOSChannels").doc(ownerId).get();
  assert.equal(channel.data()?.connection_status, "CONNECTED");
  assert.equal(channel.data()?.pending_encrypted_credentials, undefined);
  assert.equal(channel.data()?.pending_verification_id, undefined);
  assert.equal(channel.data()?.pending_verification_webhook_seen, undefined);
  const probePayments = await db.collection("PaymentTransactions")
    .where("provider_order_code", "==", 123).get();
  assert.equal(probePayments.size, 0);
  const probeInvoices = await db.collection("Invoices")
    .where("invoice_id", "==", "123").get();
  assert.equal(probeInvoices.size, 0);
});

test("valid signed unknown webhook outside channel confirmation is rejected, not acknowledged as a probe", async () => {
  const data = {
    orderCode: 456,
    amount: 3000,
    description: "unknown order",
    accountNumber: "12345678",
    reference: "unknown-valid-reference",
    transactionDateTime: "2026-12-30 10:00:00",
    currency: "VND",
    paymentLinkId: "unknown-link",
    code: "00",
    desc: "Thành công",
  };
  await assert.rejects(() => service.receiveWebhook(ownerId, {
    success: true,
    data,
    signature: createPayosWebhookSignature(data, "synthetic-checksum-key-123456"),
  }), (error) => error.code === "PAYOS_WEBHOOK_ORDER_NOT_FOUND");
});

test("payOS runtime readiness reports only configuration booleans and discloses no key material", () => {
  const status = service.getRuntimeConfigurationStatus();
  assert.deepEqual(status, {
    encryptionKeyringAvailable: true,
    webhookCallbackConfigured: true,
    returnUrlConfigured: true,
    cancelUrlConfigured: true,
  });
  assert.equal(JSON.stringify(status).includes(encryptionKey), false);
  assert.equal(JSON.stringify(status).includes("synthetic-checksum-key"), false);
});

test("provider transaction total mismatch is preserved for reconciliation and blocks another charge", async () => {
  const mismatchInvoiceId = `${invoiceId}-mismatch`;
  const mismatchContractId = `${contractId}-mismatch`;
  ids.push(`Invoices/${mismatchInvoiceId}`, `ContractBillingSummaries/${mismatchContractId}`);
  await db.collection("Invoices").doc(mismatchInvoiceId).set({
    invoice_id: mismatchInvoiceId, owner_id: ownerId, tenant_id: "payos-tenant-profile",
    tenant_user_id: tenantUserId, contract_id: mismatchContractId, room_id: "payos-room",
    property_id: "payos-property", billing_period: "12/2026", invoice_status: "UNPAID",
    total_amount: 250000, paid_amount: 0, remaining_amount: 250000,
  });
  await db.collection("ContractBillingSummaries").doc(mismatchContractId).set({ contract_id: mismatchContractId,
    owner_id: ownerId, initialized: true, schema_version: 2, unpaid_invoice_count: 1 });
  const tenant = { firebaseUid: `firebase-${tenantUserId}`, userDocumentId: tenantUserId, role: "TENANT" };
  const checkout = await service.createCheckout(tenant, mismatchInvoiceId);
  const link = provider.links.get(checkout.orderCode);
  link.status = "PAID";
  link.amountPaid = 100;
  link.amountRemaining = 249900;
  link.transactions = [{ reference: "synthetic-mismatch-reference", amount: 99 }];
  const reconciliation = await service.getTenantPaymentStatus(tenant, mismatchInvoiceId);
  assert.equal(reconciliation.status, "RECONCILIATION_REQUIRED");
  const after = (await db.collection("Invoices").doc(mismatchInvoiceId).get()).data();
  assert.equal(after.paid_amount, 0);
  const payment = await db.collection("PaymentTransactions").where("invoice_id", "==", mismatchInvoiceId).get();
  assert.equal(payment.size, 1);
  assert.equal(payment.docs[0].data().transaction_status, "SUCCESS_UNALLOCATED");
  const lock = (await db.collection("PayOSInvoiceLocks").doc(mismatchInvoiceId).get()).data();
  assert.equal(lock.status, "RECONCILIATION_REQUIRED");
  await assert.rejects(() => service.createCheckout(tenant, mismatchInvoiceId),
    (error) => error.code === "PAYOS_RECONCILIATION_REQUIRED");
});

test("Firebase-authenticated Owner and Tenant use the registered HTTP payment routes", async () => {
  const returnPage = await fetch(`${baseUrl}/api/payments/return?code=00&status=PAID`);
  assert.equal(returnPage.status, 200);
  assert.match(returnPage.headers.get("content-type"), /text\/html/);
  assert.match(await returnPage.text(), /không xác nhận thanh toán/i);
  const cancelPage = await fetch(`${baseUrl}/api/payments/cancel?status=CANCELLED`);
  assert.equal(cancelPage.status, 200);
  assert.match(await cancelPage.text(), /kiểm tra trạng thái/i);

  const routeInvoiceId = `${invoiceId}-routes`;
  const routeContractId = `${contractId}-routes`;
  ids.push(`Invoices/${routeInvoiceId}`, `ContractBillingSummaries/${routeContractId}`);
  await db.collection("Invoices").doc(routeInvoiceId).set({
    invoice_id: routeInvoiceId, owner_id: ownerId, tenant_id: "payos-tenant-profile",
    tenant_user_id: tenantUserId, contract_id: routeContractId, room_id: "payos-room",
    property_id: "payos-property", billing_period: "12/2026", invoice_status: "UNPAID",
    total_amount: 80000, paid_amount: 0, remaining_amount: 80000,
  });
  await db.collection("ContractBillingSummaries").doc(routeContractId).set({ contract_id: routeContractId,
    owner_id: ownerId, initialized: true, schema_version: 2, unpaid_invoice_count: 1 });
  const connectResponse = await fetch(`${baseUrl}/api/payments/owner-channel`, {
    method: "PUT", headers: { authorization: `Bearer ${ownerToken}`, "content-type": "application/json" },
    body: JSON.stringify({ clientId: "synthetic-client-id-123", apiKey: "synthetic-api-key-123456",
      checksumKey: "synthetic-checksum-key-123456" }),
  });
  assert.equal(connectResponse.status, 200);
  const connected = await connectResponse.json();
  assert.equal(connected.data.connected, true);
  assert.equal(JSON.stringify(connected).includes("synthetic-api-key"), false);
  const disableResponse = await fetch(`${baseUrl}/api/payments/owner-channel`, {
    method: "PATCH", headers: { authorization: `Bearer ${ownerToken}`, "content-type": "application/json" },
    body: JSON.stringify({ enabled: false }),
  });
  assert.equal(disableResponse.status, 200);
  assert.equal((await disableResponse.json()).data.enabled, false);
  const enableResponse = await fetch(`${baseUrl}/api/payments/owner-channel`, {
    method: "PATCH", headers: { authorization: `Bearer ${ownerToken}`, "content-type": "application/json" },
    body: JSON.stringify({ enabled: true }),
  });
  assert.equal(enableResponse.status, 200);
  const ownerState = await fetch(`${baseUrl}/api/payments/owner-channel`, {
    headers: { authorization: `Bearer ${ownerToken}` },
  });
  assert.equal(ownerState.status, 200);
  assert.equal((await ownerState.json()).data.connected, true);
  const checkoutResponse = await fetch(`${baseUrl}/api/payments/invoices/${routeInvoiceId}/checkout`, {
    method: "POST", headers: { authorization: `Bearer ${tenantToken}`, "content-type": "application/json" }, body: "{}",
  });
  assert.equal(checkoutResponse.status, 200);
  const checkout = (await checkoutResponse.json()).data;
  assert.equal(checkout.amount, 80000);
  const statusResponse = await fetch(`${baseUrl}/api/payments/invoices/${routeInvoiceId}/status`, {
    headers: { authorization: `Bearer ${tenantToken}` },
  });
  assert.equal(statusResponse.status, 200);
  assert.equal((await statusResponse.json()).data.status, "PENDING");
  const blockedCashPayment = await fetch(`${baseUrl}/api/billing/invoices/${routeInvoiceId}/payments/cash`, {
    method: "POST", headers: { authorization: `Bearer ${ownerToken}`, "content-type": "application/json" },
    body: JSON.stringify({ paymentId: `${routeInvoiceId}-cash-before-cancel`, amount: 10000,
      paidAt: "2026-12-30", note: "test" }),
  });
  assert.equal(blockedCashPayment.status, 409);
  assert.equal((await blockedCashPayment.json()).error.code, "PAYOS_CHECKOUT_ACTIVE");
  const cancelled = await fetch(`${baseUrl}/api/payments/invoices/${routeInvoiceId}/cancel-checkout`, {
    method: "POST", headers: { authorization: `Bearer ${ownerToken}`, "content-type": "application/json" }, body: "{}",
  });
  assert.equal(cancelled.status, 200);
  assert.equal((await cancelled.json()).data.status, "CANCELLED");
  const cashPayment = await fetch(`${baseUrl}/api/billing/invoices/${routeInvoiceId}/payments/cash`, {
    method: "POST", headers: { authorization: `Bearer ${ownerToken}`, "content-type": "application/json" },
    body: JSON.stringify({ paymentId: `${routeInvoiceId}-cash-after-cancel`, amount: 10000,
      paidAt: "2026-12-30", note: "test" }),
  });
  assert.equal(cashPayment.status, 200);
  assert.equal((await cashPayment.json()).data.invoiceId, routeInvoiceId);
  const forbidden = await fetch(`${baseUrl}/api/payments/owner-channel`, {
    headers: { authorization: `Bearer ${tenantToken}` },
  });
  assert.equal(forbidden.status, 403);
});

test("cash payment racing a verified payOS settlement cannot double-allocate invoice balance", async () => {
  const raceInvoiceId = `${invoiceId}-race`;
  const raceContractId = `${contractId}-race`;
  ids.push(`Invoices/${raceInvoiceId}`, `ContractBillingSummaries/${raceContractId}`);
  await db.collection("Invoices").doc(raceInvoiceId).set({
    invoice_id: raceInvoiceId, owner_id: ownerId, tenant_id: "payos-tenant-profile",
    tenant_user_id: tenantUserId, contract_id: raceContractId, room_id: "payos-room",
    property_id: "payos-property", billing_period: "12/2026", invoice_status: "UNPAID",
    total_amount: 80000, paid_amount: 0, remaining_amount: 80000,
  });
  await db.collection("ContractBillingSummaries").doc(raceContractId).set({
    contract_id: raceContractId, owner_id: ownerId, initialized: true,
    schema_version: 2, unpaid_invoice_count: 1,
  });
  const tenant = { firebaseUid: `firebase-${tenantUserId}`, userDocumentId: tenantUserId, role: "TENANT" };
  const checkout = await service.createCheckout(tenant, raceInvoiceId);
  const link = provider.links.get(checkout.orderCode);
  link.status = "PAID";
  link.amountPaid = 80000;
  link.amountRemaining = 0;
  link.transactions = [{ reference: "synthetic-race-reference", amount: 80000,
    transactionDateTime: "2026-12-30 10:00:00" }];
  const data = { orderCode: checkout.orderCode, amount: 80000, reference: "synthetic-race-reference" };
  const signature = createPayosWebhookSignature(data, "synthetic-checksum-key-123456");
  const [cashResult, providerResult] = await Promise.allSettled([
    fetch(`${baseUrl}/api/billing/invoices/${raceInvoiceId}/payments/cash`, {
      method: "POST", headers: { authorization: `Bearer ${ownerToken}`, "content-type": "application/json" },
      body: JSON.stringify({ paymentId: `${raceInvoiceId}-cash-race`, amount: 80000,
        paidAt: "2026-12-30", note: "test" }),
    }),
    service.receiveWebhook(ownerId, { success: true, data, signature }),
  ]);
  assert.equal(providerResult.status, "fulfilled");
  if (cashResult.status === "fulfilled") assert.equal(cashResult.value.status, 409);
  else assert.equal(cashResult.reason?.code, "PAYOS_CHECKOUT_ACTIVE");
  const invoice = (await db.collection("Invoices").doc(raceInvoiceId).get()).data();
  const summary = (await db.collection("ContractBillingSummaries").doc(raceContractId).get()).data();
  const payments = await db.collection("PaymentTransactions").where("invoice_id", "==", raceInvoiceId).get();
  assert.equal(invoice.invoice_status, "PAID");
  assert.equal(invoice.paid_amount, 80000);
  assert.equal(invoice.remaining_amount, 0);
  assert.equal(summary.unpaid_invoice_count, 0);
  assert.equal(payments.size, 1);
  assert.equal(payments.docs[0].data().payment_method, "PAYOS");
});

test("server-side per-account checkout rate limit is persistent and reuses one order", async () => {
  const limitedTenant = "rate-limited-tenant-user";
  const limitedInvoice = `${invoiceId}-rate`;
  const limitedContract = `${contractId}-rate`;
  ids.push(`Invoices/${limitedInvoice}`, `ContractBillingSummaries/${limitedContract}`);
  await db.collection("Invoices").doc(limitedInvoice).set({ invoice_id: limitedInvoice, owner_id: ownerId,
    tenant_id: "tenant-rate", tenant_user_id: limitedTenant, contract_id: limitedContract,
    room_id: "payos-room", property_id: "payos-property", billing_period: "12/2026",
    invoice_status: "UNPAID", total_amount: 1000, paid_amount: 0, remaining_amount: 1000 });
  await db.collection("ContractBillingSummaries").doc(limitedContract).set({ contract_id: limitedContract,
    owner_id: ownerId, initialized: true, schema_version: 2, unpaid_invoice_count: 1 });
  const tenant = { firebaseUid: "rate-test-firebase-uid", userDocumentId: limitedTenant, role: "TENANT" };
  const initialCreated = provider.created;
  for (let attempt = 0; attempt < 8; attempt += 1) await service.createCheckout(tenant, limitedInvoice);
  assert.equal(provider.created - initialCreated, 1);
  await assert.rejects(() => service.createCheckout(tenant, limitedInvoice), (error) => error.code === "PAYOS_RATE_LIMITED");
});

test("Owner payOS channel verification has a persistent per-owner rate limit", async () => {
  const owner = { firebaseUid: ownerId, ownerId, role: "OWNER" };
  const credentials = {
    clientId: "synthetic-client-id-123",
    apiKey: "synthetic-api-key-123456",
    checksumKey: "synthetic-checksum-key-123456",
  };
  const originalLimit = service.repository.consumePersistentRateLimit;
  let receivedScope;
  let receivedOptions;
  const sentinel = Object.assign(new Error("persistent limiter reached"), {
    code: "PAYOS_RATE_LIMITED", status: 429,
  });
  service.repository.consumePersistentRateLimit = async (scope, options) => {
    receivedScope = scope;
    receivedOptions = options;
    throw sentinel;
  };
  try {
    await assert.rejects(() => service.connectOwnerChannel(owner, credentials), sentinel);
    assert.equal(receivedScope, `channel-connect:${ownerId}`);
    assert.deepEqual(receivedOptions, { limit: 5, windowMs: 60_000 });
  } finally {
    service.repository.consumePersistentRateLimit = originalLimit;
  }

  // Exercise the Firestore transaction itself with an isolated scope, so the
  // test is deterministic regardless of prior setup or emulator state.
  const scope = `channel-connect-test:${randomUUID()}`;
  for (let attempt = 0; attempt < 5; attempt += 1) {
    await originalLimit.call(service.repository, scope, { limit: 5, windowMs: 60_000 });
  }
  await assert.rejects(
    () => originalLimit.call(service.repository, scope, { limit: 5, windowMs: 60_000 }),
    (error) => error.code === "PAYOS_RATE_LIMITED" && error.status === 429,
  );
});

test("ambiguous provider create timeout keeps one order and never submits a second request blindly", async () => {
  const timeoutTenant = "timeout-tenant-user";
  const timeoutInvoice = `${invoiceId}-timeout`;
  const timeoutContract = `${contractId}-timeout`;
  ids.push(`Invoices/${timeoutInvoice}`, `ContractBillingSummaries/${timeoutContract}`);
  await db.collection("Invoices").doc(timeoutInvoice).set({ invoice_id: timeoutInvoice, owner_id: ownerId,
    tenant_id: "tenant-timeout", tenant_user_id: timeoutTenant, contract_id: timeoutContract,
    room_id: "payos-room", property_id: "payos-property", billing_period: "12/2026",
    invoice_status: "UNPAID", total_amount: 500, paid_amount: 0, remaining_amount: 500 });
  await db.collection("ContractBillingSummaries").doc(timeoutContract).set({ contract_id: timeoutContract,
    owner_id: ownerId, initialized: true, schema_version: 2, unpaid_invoice_count: 1 });
  const tenant = { firebaseUid: "timeout-test-firebase-uid", userDocumentId: timeoutTenant, role: "TENANT" };
  provider.failCreateOnce = true;
  const initialCreated = provider.created;
  await assert.rejects(() => service.createCheckout(tenant, timeoutInvoice), (error) => error.code === "PAYOS_CREATE_UNCERTAIN");
  const lock = (await db.collection("PayOSInvoiceLocks").doc(timeoutInvoice).get()).data();
  assert.equal(lock.status, "CREATE_UNCERTAIN");
  await assert.rejects(() => service.createCheckout(tenant, timeoutInvoice), (error) => error.code === "PAYOS_ORDER_RECONCILIATION_REQUIRED");
  assert.equal(provider.created - initialCreated, 1);
});
