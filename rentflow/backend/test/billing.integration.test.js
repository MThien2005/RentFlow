const assert = require("node:assert/strict");
const { after, before, test } = require("node:test");
const { FieldValue } = require("firebase-admin/firestore");

if (process.env.FIREBASE_PROJECT_ID !== "demo-rentflow" ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error("Billing API tests require the demo-rentflow Auth and Firestore emulators.");
}
const { auth, db } = require("../src/config/firebase");
const app = require("../src/app");
const password = "Hybrid-billing-test-42!";
const userUids = [];
const paths = [];
let server;
let baseUrl;
let owner;
let manager;
let tenant;
let propertyId;

async function createUser(key, role) {
  const email = `${key}-${Date.now()}-${Math.random().toString(16).slice(2)}@example.invalid`;
  const account = await auth.createUser({ email, password, emailVerified: true });
  userUids.push(account.uid);
  await db.collection("AuthUidMappings").doc(account.uid).set({
    user_document_id: `user-${account.uid}`, user_id: `business-${account.uid}`,
  });
  await db.collection("Users").doc(`user-${account.uid}`).set({
    user_id: `business-${account.uid}`, firebase_uid: account.uid,
    full_name: key, email, role, account_status: "ACTIVE",
  });
  paths.push(`AuthUidMappings/${account.uid}`, `Users/user-${account.uid}`);
  const response = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`, {
    method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  return { uid: account.uid, token: (await response.json()).idToken };
}

async function call(path, token, method = "GET", body) {
  const response = await fetch(`${baseUrl}${path}`, {
    method, headers: { ...(token ? { authorization: `Bearer ${token}` } : {}),
      ...(body === undefined ? {} : { "content-type": "application/json" }) },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  return { status: response.status, body: await response.json() };
}

async function seedInvoice(invoiceId, { status = "UNPAID", count = 1, paid = 0, paymentParts } = {}) {
  const contractId = `contract-${invoiceId}`;
  const roomId = `room-${invoiceId}`;
  const tenantId = `tenant-${invoiceId}`;
  const data = { invoice_id: invoiceId, owner_id: owner.uid, property_id: propertyId,
    room_id: roomId, tenant_id: tenantId, tenant_user_id: `user-${tenant.uid}`,
    contract_id: contractId, billing_period: "12/2026", invoice_status: status,
    total_amount: 1000, paid_amount: paid, remaining_amount: 1000 - paid,
    detail_count: 1, detail_ids: [`${invoiceId}_0`], line_items: [],
  };
  await db.collection("Invoices").doc(invoiceId).set(data);
  await db.collection("InvoiceDetails").doc(`${invoiceId}_0`).set({
    invoice_detail_id: `${invoiceId}_0`, invoice_id: invoiceId,
    contract_id: contractId, owner_id: owner.uid, property_id: propertyId,
    room_id: roomId, tenant_id: tenantId, tenant_user_id: `user-${tenant.uid}`,
    billing_period: "12/2026", quantity: 1, unit_price: 1000,
    amount: 1000, fee_type: "RENT", name: "Tiền thuê",
  });
  await db.collection("ContractBillingSummaries").doc(contractId).set({
    contract_id: contractId, owner_id: owner.uid, initialized: true,
    schema_version: 2, unpaid_invoice_count: count,
  });
  await db.collection("Notifications").doc(`${invoiceId}_OWNER`).set({
    notification_id: `${invoiceId}_OWNER`, notification_type: "INVOICE_ISSUED", invoice_id: invoiceId,
    owner_id: owner.uid, recipient_user_id: `user-${owner.uid}`,
  });
  await db.collection("Notifications").doc(`${invoiceId}_TENANT`).set({
    notification_id: `${invoiceId}_TENANT`, notification_type: "INVOICE_ISSUED", invoice_id: invoiceId,
    owner_id: owner.uid, recipient_user_id: `user-${tenant.uid}`,
  });
  for (const [index, amount] of (paymentParts ?? (paid > 0 ? [paid] : [])).entries()) {
    const paymentId = `payment-${invoiceId}-${index}`;
    await db.collection("PaymentTransactions").doc(paymentId).set({
      transaction_id: paymentId, invoice_id: invoiceId, contract_id: contractId,
      tenant_id: tenantId, tenant_user_id: `user-${tenant.uid}`, owner_id: owner.uid,
      property_id: propertyId, room_id: roomId, billing_period: "12/2026",
      amount, payment_method: "CASH", transaction_status: "SUCCESS",
      confirmed_by: owner.uid, confirmed_at: new Date("2026-12-20T00:00:00.000Z"),
      paid_at: new Date("2026-12-20T00:00:00.000Z"),
    });
    paths.push(`PaymentTransactions/${paymentId}`);
  }
  paths.push(`Invoices/${invoiceId}`, `InvoiceDetails/${invoiceId}_0`,
    `ContractBillingSummaries/${contractId}`, `Notifications/${invoiceId}_OWNER`, `Notifications/${invoiceId}_TENANT`);
  return { contractId, roomId, tenantId };
}

before(async () => {
  owner = await createUser("billing-owner", "OWNER");
  manager = await createUser("billing-manager", "MANAGER");
  tenant = await createUser("billing-tenant", "TENANT");
  propertyId = `property-billing-${owner.uid}`;
  await db.collection("Properties").doc(propertyId).set({ owner_id: owner.uid });
  paths.push(`Properties/${propertyId}`);
  server = app.listen(0);
  await new Promise((resolve) => server.once("listening", resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  if (server) await new Promise((resolve) => server.close(resolve));
  for (const path of paths.reverse()) await db.doc(path).delete().catch(() => {});
  for (const uid of userUids) await auth.deleteUser(uid).catch(() => {});
});

test("Owner payment uses an atomic cash transaction and idempotent retry", async () => {
  const invoiceId = `invoice-pay-${Date.now()}`;
  const { contractId } = await seedInvoice(invoiceId, { count: 1 });
  const paymentId = `payment-${Date.now()}`;
  const body = { paymentId, amount: 400, paidAt: "2026-12-25", note: "Đợt 1" };
  const first = await call(`/api/billing/invoices/${invoiceId}/payments/cash`, owner.token, "POST", body);
  assert.equal(first.status, 200);
  paths.push(`PaymentTransactions/${paymentId}`, `Notifications/${invoiceId}_PAYMENT_${paymentId}`);
  assert.equal(first.body.data.remainingAmount, 600);
  const invoice = (await db.collection("Invoices").doc(invoiceId).get()).data();
  assert.equal(invoice.invoice_status, "PARTIALLY_PAID");
  assert.equal((await db.collection("PaymentTransactions").doc(paymentId).get()).data().owner_id, owner.uid);
  assert.equal((await db.collection("ContractBillingSummaries").doc(contractId).get()).data().unpaid_invoice_count, 1);

  const retry = await call(`/api/billing/invoices/${invoiceId}/payments/cash`, owner.token, "POST", body);
  assert.equal(retry.status, 200);
  assert.equal(retry.body.data.idempotent, true);
  assert.equal((await db.collection("PaymentTransactions").where("invoice_id", "==", invoiceId).get()).size, 1);

  const second = await call(`/api/billing/invoices/${invoiceId}/payments/cash`, owner.token, "POST", {
    paymentId: `${paymentId}-2`, amount: 600, paidAt: "2026-12-25", note: "Đợt 2",
  });
  assert.equal(second.status, 200);
  paths.push(`PaymentTransactions/${paymentId}-2`, `Notifications/${invoiceId}_PAYMENT_${paymentId}-2`);
  assert.equal(second.body.data.remainingAmount, 0);
  assert.equal((await db.collection("Invoices").doc(invoiceId).get()).data().invoice_status, "PAID");
  assert.equal((await db.collection("ContractBillingSummaries").doc(contractId).get()).data().unpaid_invoice_count, 0);
});

test("rejects overpayment, Manager/Tenant payment and invalid input", async () => {
  const invoiceId = `invoice-deny-${Date.now()}`;
  await seedInvoice(invoiceId, { count: 1 });
  const path = `/api/billing/invoices/${invoiceId}/payments/cash`;
  assert.equal((await call(path, owner.token, "POST", { paymentId: "too-much", amount: 1001, paidAt: "2026-12-25", note: "" })).status, 409);
  assert.equal((await call(path, manager.token, "POST", { paymentId: "manager-pay", amount: 100, paidAt: "2026-12-25", note: "" })).status, 403);
  assert.equal((await call(path, tenant.token, "POST", { paymentId: "tenant-pay", amount: 100, paidAt: "2026-12-25", note: "" })).status, 403);
  assert.equal((await call(path, owner.token, "POST", { paymentId: "bad-date", amount: 100, paidAt: "2026-02-30", note: "" })).status, 400);
});

test("deletes only unpaid invoices, writes an audit snapshot and decrements summary", async () => {
  const invoiceId = `invoice-delete-${Date.now()}`;
  const { contractId } = await seedInvoice(invoiceId, { count: 1 });
  const response = await call(`/api/billing/invoices/${invoiceId}`, owner.token, "DELETE");
  assert.equal(response.status, 200);
  assert.equal((await db.collection("Invoices").doc(invoiceId).get()).exists, false);
  assert.equal((await db.collection("InvoiceDetails").doc(`${invoiceId}_0`).get()).exists, false);
  assert.equal((await db.collection("ContractBillingSummaries").doc(contractId).get()).data().unpaid_invoice_count, 0);
  assert.equal((await db.collection("InvoiceDeletionAudits").doc(response.body.data.deletionId).get()).exists, true);
  paths.push(`InvoiceDeletionAudits/${response.body.data.deletionId}`, `InvoiceDeletionAuditPointers/${invoiceId}`);
});

test("deletes a legacy unpaid invoice only after validating its complete detail ledger", async () => {
  const invoiceId = `invoice-legacy-delete-${Date.now()}`;
  const { contractId, roomId, tenantId } = await seedInvoice(invoiceId, { count: 1 });
  const invoiceRef = db.collection("Invoices").doc(invoiceId);
  const invoice = (await invoiceRef.get()).data();
  delete invoice.detail_count;
  delete invoice.detail_ids;
  await invoiceRef.set(invoice);

  await db.collection("InvoiceDetails").doc(`${invoiceId}_0`).set({
    invoice_detail_id: `${invoiceId}_0`, invoice_id: invoiceId,
    contract_id: contractId, owner_id: owner.uid, property_id: propertyId,
    room_id: roomId, tenant_id: tenantId, tenant_user_id: `user-${tenant.uid}`,
    billing_period: "12/2026", fee_type: "RENT", name: "Tiền thuê",
    quantity: 1, unit_price: 1000, amount: 1000,
  });

  const response = await call(`/api/billing/invoices/${invoiceId}`, owner.token, "DELETE");
  assert.equal(response.status, 200);
  assert.equal((await invoiceRef.get()).exists, false);
  assert.equal((await db.collection("InvoiceDetails").doc(`${invoiceId}_0`).get()).exists, false);
  const audit = (await db.collection("InvoiceDeletionAudits").doc(response.body.data.deletionId).get()).data();
  assert.equal(audit.invoice_id, invoiceId);
  assert.equal(audit.detail_snapshots.length, 1);
  assert.equal((await db.collection("ContractBillingSummaries").doc(contractId).get()).get("unpaid_invoice_count"), 0);
});

test("deleting an issued invoice also removes normalized details when embedded snapshots exist", async () => {
  const invoiceId = `invoice-embedded-delete-${Date.now()}`;
  await seedInvoice(invoiceId, { count: 1 });
  const detail = (await db.collection("InvoiceDetails").doc(`${invoiceId}_0`).get()).data();
  await db.collection("Invoices").doc(invoiceId).update({ line_items: [detail] });
  const response = await call(`/api/billing/invoices/${invoiceId}`, owner.token, "DELETE");
  assert.equal(response.status, 200);
  paths.push(`InvoiceDeletionAudits/${response.body.data.deletionId}`, `InvoiceDeletionAuditPointers/${invoiceId}`);
  assert.equal((await db.collection("InvoiceDetails").doc(`${invoiceId}_0`).get()).exists, false);
  const audit = (await db.collection("InvoiceDeletionAudits").doc(response.body.data.deletionId).get()).data();
  assert.equal(audit.detail_snapshots.length, 1);
  assert.equal(audit.invoice_snapshot.line_items.length, 1);
});

test("cancels a paid invoice with audit and retains its real payment transaction", async () => {
  const paidId = `invoice-paid-delete-${Date.now()}`;
  await seedInvoice(paidId, { status: "PAID", count: 0, paid: 1000 });
  const path = `/api/billing/invoices/${paidId}`;
  assert.equal((await call(path, owner.token, "DELETE")).status, 400,
    "paid invoice cancellation requires an audit reason");
  const response = await call(path, owner.token, "DELETE", { reason: "Hủy do lập nhầm" });
  assert.equal(response.status, 200, JSON.stringify(response.body));
  paths.push(`InvoiceDeletionAudits/${response.body.data.deletionId}`, `InvoiceDeletionAuditPointers/${paidId}`);
  const cancelled = (await db.collection("Invoices").doc(paidId).get()).data();
  assert.equal(cancelled.invoice_status, "CANCELLED");
  assert.equal(cancelled.paid_amount, 1000);
  assert.equal(cancelled.cancellation_reason, "Hủy do lập nhầm");
  assert.equal(cancelled.refund_issued, undefined, "cancellation never claims a refund");
  const audit = (await db.collection("InvoiceDeletionAudits").doc(response.body.data.deletionId).get()).data();
  assert.equal(audit.deletion_type, "CANCELLED_WITH_PAYMENTS");
  assert.equal(audit.retained_amount_received, 1000);
  assert.equal(audit.refund_issued, false);
  assert.equal(audit.payment_snapshots.length, 1);
  assert.equal((await db.collection("PaymentTransactions").where("invoice_id", "==", paidId).get()).size, 1);
  assert.equal((await db.collection("ContractBillingSummaries").doc(`contract-${paidId}`).get()).data().unpaid_invoice_count, 0);
  assert.equal((await call(path, owner.token, "DELETE", { reason: "Hủy do lập nhầm" })).body.data.alreadyCancelled, true);

  const unpaidId = `invoice-manager-delete-${Date.now()}`;
  await seedInvoice(unpaidId, { count: 1 });
  assert.equal((await call(`/api/billing/invoices/${unpaidId}`, manager.token, "DELETE", { reason: "x" })).status, 403);
});

test("cancels a paid invoice when a legacy normalized detail omits room_id", async () => {
  const invoiceId = `invoice-paid-legacy-room-${Date.now()}`;
  await seedInvoice(invoiceId, { status: "PAID", count: 1, paid: 1000 });
  const detailRef = db.collection("InvoiceDetails").doc(`${invoiceId}_0`);
  await detailRef.update({ room_id: FieldValue.delete() });

  const response = await call(`/api/billing/invoices/${invoiceId}`, owner.token, "DELETE", {
    reason: "Hủy hóa đơn legacy cần điều chỉnh",
  });
  assert.equal(response.status, 200, JSON.stringify(response.body));
  paths.push(`InvoiceDeletionAudits/${response.body.data.deletionId}`,
    `InvoiceDeletionAuditPointers/${invoiceId}`);
  const cancelled = (await db.collection("Invoices").doc(invoiceId).get()).data();
  assert.equal(cancelled.invoice_status, "CANCELLED");
  assert.equal(cancelled.paid_amount, 1000);
  assert.equal((await db.collection("PaymentTransactions")
    .where("invoice_id", "==", invoiceId).get()).size, 1);
});

test("cancels a partially paid invoice with multiple transactions and decrements the unpaid summary once", async () => {
  const invoiceId = `invoice-partial-delete-${Date.now()}`;
  const { contractId } = await seedInvoice(invoiceId, {
    status: "PARTIALLY_PAID", count: 1, paid: 600, paymentParts: [200, 400],
  });
  const response = await call(`/api/billing/invoices/${invoiceId}`, owner.token, "DELETE", {
    reason: "Owner đã thỏa thuận miễn phần còn lại",
  });
  assert.equal(response.status, 200, JSON.stringify(response.body));
  paths.push(`InvoiceDeletionAudits/${response.body.data.deletionId}`, `InvoiceDeletionAuditPointers/${invoiceId}`);
  const invoice = (await db.collection("Invoices").doc(invoiceId).get()).data();
  assert.equal(invoice.invoice_status, "CANCELLED");
  assert.equal(invoice.paid_amount, 600);
  assert.equal(invoice.remaining_amount, 400);
  const audit = (await db.collection("InvoiceDeletionAudits").doc(response.body.data.deletionId).get()).data();
  assert.equal(audit.payment_snapshots.length, 2);
  assert.equal(audit.payment_snapshots.reduce((sum, payment) => sum + payment.amount, 0), 600);
  assert.equal(audit.refund_issued, false);
  assert.equal((await db.collection("ContractBillingSummaries").doc(contractId).get()).data().unpaid_invoice_count, 0);
});

test("payment racing with Owner deletion leaves either an audited cancellation or an unpaid hard delete", async () => {
  const invoiceId = `invoice-delete-payment-race-${Date.now()}`;
  const { contractId } = await seedInvoice(invoiceId, { count: 1 });
  const paymentId = `payment-delete-race-${Date.now()}`;
  const [paymentResponse, deleteResponse] = await Promise.all([
    call(`/api/billing/invoices/${invoiceId}/payments/cash`, owner.token, "POST", {
      paymentId, amount: 400, paidAt: "2026-12-25", note: "Thanh toán đồng thời",
    }),
    call(`/api/billing/invoices/${invoiceId}`, owner.token, "DELETE", {
      reason: "Hủy để điều chỉnh hóa đơn",
    }),
  ]);
  assert.equal(deleteResponse.status, 200, JSON.stringify(deleteResponse.body));
  paths.push(`InvoiceDeletionAudits/${deleteResponse.body.data.deletionId}`,
    `InvoiceDeletionAuditPointers/${invoiceId}`,
    `Notifications/${invoiceId}_PAYMENT_${paymentId}`,
    `PaymentTransactions/${paymentId}`);
  assert.ok([200, 404].includes(paymentResponse.status), JSON.stringify(paymentResponse.body));

  const invoiceSnapshot = await db.collection("Invoices").doc(invoiceId).get();
  const paymentSnapshot = await db.collection("PaymentTransactions").doc(paymentId).get();
  const summary = (await db.collection("ContractBillingSummaries").doc(contractId).get()).data();
  assert.equal(summary.unpaid_invoice_count, 0);
  if (!invoiceSnapshot.exists) {
    assert.equal(paymentSnapshot.exists, false, "a payment must not survive a deleted unpaid invoice");
    assert.equal(deleteResponse.body.data.cancelled, false);
  } else {
    const invoice = invoiceSnapshot.data();
    assert.equal(invoice.invoice_status, "CANCELLED");
    assert.equal(invoice.paid_amount, 400);
    assert.equal(paymentSnapshot.exists, true);
    const audit = (await db.collection("InvoiceDeletionAudits").doc(deleteResponse.body.data.deletionId).get()).data();
    assert.equal(audit.payment_snapshots.length, 1);
    assert.equal(audit.payment_snapshots[0].transaction_id, paymentId);
    assert.equal(audit.retained_amount_received, 400);
    assert.equal(audit.refund_issued, false);
  }
});

test("invoice issue API validates sources and atomically writes invoice, details, notifications, and summary", async () => {
  const suffix = `${Date.now()}`;
  const roomId = `issue-room-${suffix}`;
  const contractId = `issue-contract-${suffix}`;
  const tenantId = `issue-tenant-${suffix}`;
  const invoiceId = `${roomId}_202612`;
  const now = new Date();
  const tenantUserId = `user-${tenant.uid}`;
  await db.collection("Rooms").doc(roomId).set({ room_id: roomId, property_id: propertyId, room_status: "OCCUPIED" });
  await db.collection("Tenants").doc(tenantId).set({ tenant_id: tenantId, owner_id: owner.uid,
    user_id: tenantUserId, link_status: "LINKED" });
  await db.collection("Contracts").doc(contractId).set({ contract_id: contractId,
    owner_id: owner.uid, property_id: propertyId, room_id: roomId, tenant_id: tenantId,
    representative_tenant_id: tenantId, contract_status: "ACTIVE",
    start_date: new Date("2026-12-01T00:00:00.000Z"), end_date: new Date("2027-12-31T00:00:00.000Z"),
    monthly_rent: 6500000 });
  await db.collection("ContractBillingSummaries").doc(contractId).set({ contract_id: contractId,
    owner_id: owner.uid, initialized: true, schema_version: 2, unpaid_invoice_count: 0 });
  paths.push(`Rooms/${roomId}`, `Tenants/${tenantId}`, `Contracts/${contractId}`, `ContractBillingSummaries/${contractId}`);
  const start = "2026-12-01T00:00:00.000Z";
  const end = "2026-12-31T00:00:00.000Z";
  const line = { invoice_detail_id: `${invoiceId}_0`, fee_type: "RENT",
    description: "Tiền thuê phòng", quantity: 1, unit_price: 6500000, amount: 6500000,
    monthly_rent_snapshot: 6500000, rent_calculation_method: "FULL_MONTH",
    rent_days: 31, rent_period_days: 31, rent_start_date: start, rent_end_date: end,
    tenant_user_id: "forged-client-tenant-user" };
  const body = { invoiceId, propertyId, invoice: { invoice_id: invoiceId, invoice_type: "REGULAR",
    property_id: propertyId, room_id: roomId, contract_id: contractId,
    // A caller-supplied account ID must be ignored. The backend derives this
    // relationship from the Tenant profile and its AuthUidMapping.
    tenant_id: tenantId, tenant_user_id: "forged-client-tenant-user", billing_period: "12/2026",
    period_start: start, period_end: end, due_date: "2027-01-05T00:00:00.000Z",
    monthly_rent_snapshot: 6500000, total_amount: 6500000,
    property_name: "TQB", room_code: "P301", tenant_name: "Tenant",
    rent_calculation_method: "FULL_MONTH", rent_days: 31, rent_period_days: 31,
    rent_start_date: start, rent_end_date: end,
    electricity_billing_mode: "BY_KWH", water_billing_mode: "BY_M3" }, details: [line] };
  const response = await call("/api/billing/invoices", owner.token, "POST", body);
  assert.equal(response.status, 200, JSON.stringify(response.body));
  paths.push(`Invoices/${invoiceId}`, `InvoiceDetails/${invoiceId}_0`,
    `Notifications/${invoiceId}_OWNER`, `Notifications/${invoiceId}_TENANT`);
  const invoice = (await db.collection("Invoices").doc(invoiceId).get()).data();
  assert.equal(invoice.invoice_status, "UNPAID");
  assert.equal(invoice.total_amount, 6500000);
  assert.equal(invoice.tenant_user_id, tenantUserId, "Backend resolves linked identity from the Tenant profile, ignoring forged client identity");
  assert.equal((await db.collection("InvoiceDetails").doc(`${invoiceId}_0`).get()).data().owner_id, owner.uid);
  assert.equal((await db.collection("InvoiceDetails").doc(`${invoiceId}_0`).get()).data().room_id, roomId);
  assert.equal((await db.collection("ContractBillingSummaries").doc(contractId).get()).data().unpaid_invoice_count, 1);
  assert.equal((await db.collection("Notifications").doc(`${invoiceId}_TENANT`).get()).data().recipient_user_id, tenantUserId);
  const retry = await call("/api/billing/invoices", owner.token, "POST", body);
  assert.equal(retry.status, 200);
  assert.equal(retry.body.data.idempotent, true);
  const concurrent = await Promise.all([
    call("/api/billing/invoices", owner.token, "POST", body),
    call("/api/billing/invoices", owner.token, "POST", body),
  ]);
  assert.deepEqual(concurrent.map((result) => result.status), [200, 200]);
  assert.ok(concurrent.every((result) => result.body.data.idempotent === true));
  assert.equal((await db.collection("InvoiceDetails").where("invoice_id", "==", invoiceId).get()).size, 1);
  const retainedPaymentId = `payment-reissue-guard-${suffix}`;
  assert.equal((await call(`/api/billing/invoices/${invoiceId}/payments/cash`, owner.token, "POST", {
    paymentId: retainedPaymentId, amount: 6500000, paidAt: "2026-12-25", note: "Đã thu",
  })).status, 200);
  paths.push(`PaymentTransactions/${retainedPaymentId}`,
    `Notifications/${invoiceId}_PAYMENT_${retainedPaymentId}`);
  const cancelledResponse = await call(`/api/billing/invoices/${invoiceId}`, owner.token, "DELETE", {
    reason: "Hủy hóa đơn để điều chỉnh",
  });
  assert.equal(cancelledResponse.status, 200, JSON.stringify(cancelledResponse.body));
  paths.push(`InvoiceDeletionAudits/${cancelledResponse.body.data.deletionId}`,
    `InvoiceDeletionAuditPointers/${invoiceId}`);
  const reissueId = `${invoiceId}_${contractId}_r1`;
  const reissue = structuredClone(body);
  reissue.invoiceId = reissueId;
  reissue.invoice.invoice_id = reissueId;
  reissue.details[0].invoice_detail_id = `${reissueId}_0`;
  const reissueResponse = await call("/api/billing/invoices", owner.token, "POST", reissue);
  assert.equal(reissueResponse.status, 409, JSON.stringify(reissueResponse.body));
  assert.equal(reissueResponse.body.error.code, "CANCELLED_INVOICE_FUNDS_REQUIRE_RECONCILIATION");
  assert.equal((await db.collection("Invoices").doc(reissueId).get()).exists, false);
  assert.equal((await db.collection("ContractBillingSummaries").doc(contractId).get())
    .data().unpaid_invoice_count, 0);
  assert.equal((await db.collection("PaymentTransactions").doc(retainedPaymentId).get()).exists, true);

  const forgedProperty = `${propertyId}-forged`;
  const forgedInvoiceId = `${roomId}_202701`;
  const forgedStart = "2027-01-01T00:00:00.000Z";
  const forgedEnd = "2027-01-31T00:00:00.000Z";
  const forged = structuredClone(body);
  forged.invoiceId = forgedInvoiceId;
  forged.propertyId = forgedProperty;
  forged.invoice = { ...forged.invoice, invoice_id: forgedInvoiceId, property_id: forgedProperty,
    billing_period: "01/2027", period_start: forgedStart, period_end: forgedEnd,
    due_date: "2027-02-05T00:00:00.000Z", rent_start_date: forgedStart,
    rent_end_date: forgedEnd };
  forged.details = [{ ...forged.details[0], invoice_detail_id: `${forgedInvoiceId}_0`,
    rent_start_date: forgedStart, rent_end_date: forgedEnd }];
  assert.equal((await call("/api/billing/invoices", owner.token, "POST", forged)).status, 403,
    "the authorization middleware rejects a forged property before billing validation");
  assert.equal((await db.collection("Invoices").doc(forgedInvoiceId).get()).exists, false);
});

test("replacement contract can be billed in a period that has a paid invoice for the prior contract", async () => {
  const suffix = `${Date.now()}-${Math.random().toString(16).slice(2, 6)}`;
  const roomId = `replacement-room-${suffix}`;
  const previousContractId = `previous-contract-${suffix}`;
  const currentContractId = `current-contract-${suffix}`;
  const currentTenantId = `current-tenant-${suffix}`;
  const legacyInvoiceId = `${roomId}_202612`;
  const currentInvoiceId = `${legacyInvoiceId}_${currentContractId}`;
  const tenantUserId = `user-${tenant.uid}`;
  const periodStart = "2026-12-01T00:00:00.000Z";
  const periodEnd = "2026-12-31T00:00:00.000Z";
  const activeStart = "2026-12-29T00:00:00.000Z";
  const rentAmount = Math.floor(6500000 * 3 / 31);

  await db.collection("Rooms").doc(roomId).set({ room_id: roomId,
    property_id: propertyId, room_status: "OCCUPIED" });
  await db.collection("Contracts").doc(previousContractId).set({ contract_id: previousContractId,
    owner_id: owner.uid, property_id: propertyId, room_id: roomId,
    tenant_id: `previous-tenant-${suffix}`, representative_tenant_id: `previous-tenant-${suffix}`,
    contract_status: "ENDED", start_date: new Date("2026-12-07T00:00:00.000Z"),
    end_date: new Date("2027-12-06T00:00:00.000Z"), move_out_date: new Date("2026-12-29T00:00:00.000Z"),
    monthly_rent: 6500000 });
  await db.collection("Tenants").doc(currentTenantId).set({ tenant_id: currentTenantId,
    owner_id: owner.uid, user_id: tenantUserId, link_status: "LINKED" });
  await db.collection("Contracts").doc(currentContractId).set({ contract_id: currentContractId,
    owner_id: owner.uid, property_id: propertyId, room_id: roomId, tenant_id: currentTenantId,
    representative_tenant_id: currentTenantId, contract_status: "ACTIVE",
    start_date: new Date(activeStart), end_date: new Date("2027-12-28T17:00:00.000Z"),
    monthly_rent: 6500000 });
  await db.collection("ContractBillingSummaries").doc(currentContractId).set({
    contract_id: currentContractId, owner_id: owner.uid, initialized: true,
    schema_version: 2, unpaid_invoice_count: 0 });
  await db.collection("Invoices").doc(legacyInvoiceId).set({ invoice_id: legacyInvoiceId,
    owner_id: owner.uid, property_id: propertyId, room_id: roomId,
    contract_id: previousContractId, tenant_id: `previous-tenant-${suffix}`,
    billing_period: "12/2026", invoice_status: "PAID", total_amount: 6500000,
    paid_amount: 6500000, remaining_amount: 0 });
  paths.push(`Rooms/${roomId}`, `Contracts/${previousContractId}`,
    `Contracts/${currentContractId}`, `Tenants/${currentTenantId}`,
    `ContractBillingSummaries/${currentContractId}`, `Invoices/${legacyInvoiceId}`,
    `Invoices/${currentInvoiceId}`, `InvoiceDetails/${currentInvoiceId}_0`,
    `Notifications/${currentInvoiceId}_OWNER`, `Notifications/${currentInvoiceId}_TENANT`);

  const line = { invoice_detail_id: `${currentInvoiceId}_0`, fee_type: "RENT",
    description: "Tiền thuê phòng · Tính theo ngày", quantity: 1,
    unit_price: rentAmount, amount: rentAmount, monthly_rent_snapshot: 6500000,
    rent_calculation_method: "ACTUAL_DAYS", rent_days: 3, rent_period_days: 31,
    rent_start_date: activeStart, rent_end_date: periodEnd };
  const body = { invoiceId: currentInvoiceId, propertyId, invoice: {
    invoice_id: currentInvoiceId, invoice_type: "REGULAR", property_id: propertyId,
    room_id: roomId, contract_id: currentContractId, tenant_id: currentTenantId,
    billing_period: "12/2026", period_start: periodStart, period_end: periodEnd,
    due_date: "2027-01-05T00:00:00.000Z", monthly_rent_snapshot: 6500000,
    total_amount: rentAmount, property_name: "TQB", room_code: "P301", tenant_name: "Tenant",
    rent_calculation_method: "ACTUAL_DAYS", rent_days: 3, rent_period_days: 31,
    rent_start_date: activeStart, rent_end_date: periodEnd,
    electricity_billing_mode: "BY_KWH", water_billing_mode: "BY_M3" }, details: [line] };
  const response = await call("/api/billing/invoices", owner.token, "POST", body);
  assert.equal(response.status, 200, JSON.stringify(response.body));
  const currentInvoice = (await db.collection("Invoices").doc(currentInvoiceId).get()).data();
  assert.equal(currentInvoice.contract_id, currentContractId);
  assert.equal(currentInvoice.total_amount, rentAmount);
  assert.equal((await db.collection("Invoices").doc(legacyInvoiceId).get()).data().contract_id, previousContractId);
  assert.equal((await db.collection("ContractBillingSummaries").doc(currentContractId).get()).get("unpaid_invoice_count"), 1);
  assert.equal((await db.collection("InvoiceDetails").where("invoice_id", "==", currentInvoiceId).get()).size, 1);

  const retry = await call("/api/billing/invoices", owner.token, "POST", body);
  assert.equal(retry.status, 200);
  assert.equal(retry.body.data.idempotent, true);
  assert.equal((await db.collection("InvoiceDetails").where("invoice_id", "==", currentInvoiceId).get()).size, 1);
});

test("invoice issue refuses an occupied room whose contract has no Tenant profile", async () => {
  const suffix = `${Date.now()}-${Math.random().toString(16).slice(2, 6)}`;
  const roomId = `no-tenant-room-${suffix}`;
  const contractId = `no-tenant-contract-${suffix}`;
  const missingTenantId = `missing-tenant-profile-${suffix}`;
  const invoiceId = `${roomId}_202612_${contractId}`;
  const start = "2026-12-01T00:00:00.000Z";
  const end = "2026-12-31T00:00:00.000Z";
  await db.collection("Rooms").doc(roomId).set({
    room_id: roomId, property_id: propertyId, room_status: "OCCUPIED",
  });
  await db.collection("Contracts").doc(contractId).set({
    contract_id: contractId, owner_id: owner.uid, property_id: propertyId,
    room_id: roomId, tenant_id: missingTenantId,
    representative_tenant_id: missingTenantId, contract_status: "ACTIVE",
    start_date: new Date(start), end_date: new Date("2027-12-31T00:00:00.000Z"),
    monthly_rent: 6500000,
  });
  await db.collection("ContractBillingSummaries").doc(contractId).set({
    contract_id: contractId, owner_id: owner.uid, initialized: true,
    schema_version: 2, unpaid_invoice_count: 0,
  });
  paths.push(`Rooms/${roomId}`, `Contracts/${contractId}`,
    `ContractBillingSummaries/${contractId}`);

  const line = {
    invoice_detail_id: `${invoiceId}_0`, fee_type: "RENT",
    description: "Tiền thuê phòng", quantity: 1, unit_price: 6500000,
    amount: 6500000, monthly_rent_snapshot: 6500000,
    rent_calculation_method: "FULL_MONTH", rent_days: 31,
    rent_period_days: 31, rent_start_date: start, rent_end_date: end,
  };
  const body = {
    invoiceId, propertyId,
    invoice: {
      invoice_id: invoiceId, invoice_type: "REGULAR", property_id: propertyId,
      room_id: roomId, contract_id: contractId, tenant_id: missingTenantId,
      billing_period: "12/2026", period_start: start, period_end: end,
      due_date: "2027-01-05T00:00:00.000Z", monthly_rent_snapshot: 6500000,
      total_amount: 6500000, property_name: "TQB", room_code: "P301",
      tenant_name: "Hồ sơ không tồn tại", rent_calculation_method: "FULL_MONTH",
      rent_days: 31, rent_period_days: 31, rent_start_date: start,
      rent_end_date: end, electricity_billing_mode: "BY_KWH",
      water_billing_mode: "BY_M3",
    },
    details: [line],
  };
  const response = await call("/api/billing/invoices", owner.token, "POST", body);
  assert.equal(response.status, 409, JSON.stringify(response.body));
  assert.equal((await db.collection("Invoices").doc(invoiceId).get()).exists, false);
  assert.equal((await db.collection("InvoiceDetails").doc(`${invoiceId}_0`).get()).exists, false);
  assert.equal((await db.collection("Notifications").doc(`${invoiceId}_OWNER`).get()).exists, false);
  assert.equal((await db.collection("Notifications").doc(`${invoiceId}_TENANT`).get()).exists, false);
  assert.equal((await db.collection("ContractBillingSummaries").doc(contractId).get()).data().unpaid_invoice_count, 0);
});

test("invoice issue refuses a vacant room even if stale active tenancy data remains", async () => {
  const suffix = `${Date.now()}-${Math.random().toString(16).slice(2, 6)}`;
  const roomId = `vacant-room-${suffix}`;
  const contractId = `stale-contract-${suffix}`;
  const tenantId = `vacant-tenant-${suffix}`;
  const invoiceId = `${roomId}_202612_${contractId}`;
  const start = "2026-12-01T00:00:00.000Z";
  const end = "2026-12-31T00:00:00.000Z";
  await db.collection("Rooms").doc(roomId).set({
    room_id: roomId, property_id: propertyId, room_status: "VACANT",
  });
  await db.collection("Tenants").doc(tenantId).set({
    tenant_id: tenantId, owner_id: owner.uid, user_id: null,
  });
  await db.collection("Contracts").doc(contractId).set({
    contract_id: contractId, owner_id: owner.uid, property_id: propertyId,
    room_id: roomId, tenant_id: tenantId, representative_tenant_id: tenantId,
    contract_status: "ACTIVE", start_date: new Date(start),
    end_date: new Date("2027-12-31T00:00:00.000Z"), monthly_rent: 6500000,
  });
  await db.collection("ContractBillingSummaries").doc(contractId).set({
    contract_id: contractId, owner_id: owner.uid, initialized: true,
    schema_version: 2, unpaid_invoice_count: 0,
  });
  paths.push(`Rooms/${roomId}`, `Tenants/${tenantId}`, `Contracts/${contractId}`,
    `ContractBillingSummaries/${contractId}`);
  const body = {
    invoiceId, propertyId,
    invoice: {
      invoice_id: invoiceId, invoice_type: "REGULAR", property_id: propertyId,
      room_id: roomId, contract_id: contractId, tenant_id: tenantId,
      billing_period: "12/2026", period_start: start, period_end: end,
      due_date: "2027-01-05T00:00:00.000Z", monthly_rent_snapshot: 6500000,
      total_amount: 6500000, property_name: "TQB", room_code: "P301",
      tenant_name: "Tenant", rent_calculation_method: "FULL_MONTH",
      rent_days: 31, rent_period_days: 31, rent_start_date: start,
      rent_end_date: end, electricity_billing_mode: "BY_KWH",
      water_billing_mode: "BY_M3",
    },
    details: [{
      invoice_detail_id: `${invoiceId}_0`, fee_type: "RENT",
      description: "Tiền thuê phòng", quantity: 1, unit_price: 6500000,
      amount: 6500000, monthly_rent_snapshot: 6500000,
      rent_calculation_method: "FULL_MONTH", rent_days: 31,
      rent_period_days: 31, rent_start_date: start, rent_end_date: end,
    }],
  };
  const response = await call("/api/billing/invoices", owner.token, "POST", body);
  assert.equal(response.status, 409, JSON.stringify(response.body));
  assert.equal(response.body.error?.code, "ROOM_NOT_OCCUPIED");
  assert.equal((await db.collection("Invoices").doc(invoiceId).get()).exists, false);
  assert.equal((await db.collection("InvoiceDetails").doc(`${invoiceId}_0`).get()).exists, false);
  assert.equal((await db.collection("ContractBillingSummaries").doc(contractId).get()).get("unpaid_invoice_count"), 0);
});

test("unlinked Tenant profiles can receive regular and final settlement invoices without account identity", async () => {
  const suffix = `${Date.now()}-${Math.random().toString(16).slice(2, 6)}`;
  const periodStart = "2026-12-01T00:00:00.000Z";
  const periodEnd = "2026-12-31T00:00:00.000Z";
  async function seedUnlinked(kind, startDay, endDay) {
    const roomId = `unlinked-room-${kind}-${suffix}`;
    const contractId = `unlinked-contract-${kind}-${suffix}`;
    const tenantId = `unlinked-profile-${kind}-${suffix}`;
    const invoiceId = kind === "final" ? `${roomId}_FINAL_${contractId}` : `${roomId}_202612`;
    const moveOut = kind === "final" ? "2026-12-29T00:00:00.000Z" : null;
    const activeEnd = moveOut ?? "2026-12-31T00:00:00.000Z";
    const days = kind === "final" ? 6 : 8;
    const amount = Math.floor(6500000 * days / 31);
    await db.collection("Rooms").doc(roomId).set({ room_id: roomId, property_id: propertyId, room_status: "OCCUPIED" });
    await db.collection("Tenants").doc(tenantId).set(kind === "regular"
      ? { tenant_id: tenantId, owner_id: owner.uid, user_id: null }
      : { tenant_id: tenantId, owner_id: owner.uid, user_id: null, link_status: "UNLINKED" });
    await db.collection("Contracts").doc(contractId).set({ contract_id: contractId,
      owner_id: owner.uid, property_id: propertyId, room_id: roomId, tenant_id: tenantId,
      representative_tenant_id: tenantId, contract_status: "ACTIVE",
      start_date: new Date(`2026-12-${String(startDay).padStart(2, "0")}T00:00:00.000Z`),
      end_date: new Date("2027-12-31T00:00:00.000Z"), monthly_rent: 6500000 });
    await db.collection("ContractBillingSummaries").doc(contractId).set({ contract_id: contractId,
      owner_id: owner.uid, initialized: true, schema_version: 2, unpaid_invoice_count: 0 });
    const start = `2026-12-${String(startDay).padStart(2, "0")}T00:00:00.000Z`;
    const end = activeEnd;
    const line = { invoice_detail_id: `${invoiceId}_0`, fee_type: "RENT",
      description: "Tiền thuê phòng", quantity: 1, unit_price: amount, amount,
      monthly_rent_snapshot: 6500000, rent_calculation_method: "ACTUAL_DAYS",
      rent_days: days, rent_period_days: 31, rent_start_date: start, rent_end_date: end };
    const body = { invoiceId, propertyId, invoice: { invoice_id: invoiceId,
      invoice_type: kind === "final" ? "FINAL_SETTLEMENT" : "REGULAR",
      property_id: propertyId, room_id: roomId, contract_id: contractId,
      tenant_id: tenantId, tenant_user_id: "client-chosen-account-is-ignored",
      billing_period: "12/2026", period_start: periodStart, period_end: periodEnd,
      due_date: "2027-01-05T00:00:00.000Z", monthly_rent_snapshot: 6500000,
      total_amount: amount, property_name: "TQB", room_code: roomId, tenant_name: "Unlinked Tenant",
      rent_calculation_method: "ACTUAL_DAYS", rent_days: days, rent_period_days: 31,
      rent_start_date: start, rent_end_date: end,
      electricity_billing_mode: "BY_KWH", water_billing_mode: "BY_M3",
      ...(kind === "final" ? { final_settlement_contract_id: contractId,
        final_settlement_tenant_id: tenantId, final_settlement_move_out_date: moveOut } : {})
    }, details: [line] };
    return { roomId, contractId, tenantId, invoiceId, amount, body };
  }

  const regular = await seedUnlinked("regular", 24, 31);
  const regularResult = await call("/api/billing/invoices", owner.token, "POST", regular.body);
  assert.equal(regularResult.status, 200, JSON.stringify(regularResult.body));
  paths.push(`Rooms/${regular.roomId}`, `Tenants/${regular.tenantId}`, `Contracts/${regular.contractId}`,
    `ContractBillingSummaries/${regular.contractId}`, `Invoices/${regular.invoiceId}`,
    `InvoiceDetails/${regular.invoiceId}_0`, `Notifications/${regular.invoiceId}_OWNER`);
  const regularStored = (await db.collection("Invoices").doc(regular.invoiceId).get()).data();
  assert.equal(regularStored.tenant_id, regular.tenantId);
  assert.equal(regularStored.tenant_user_id, null);
  assert.equal(regularStored.total_amount, 1677419);
  assert.equal((await db.collection("Notifications").doc(`${regular.invoiceId}_TENANT`).get()).exists, false);

  const final = await seedUnlinked("final", 24, 29);
  const finalResult = await call("/api/billing/invoices", owner.token, "POST", final.body);
  assert.equal(finalResult.status, 200, JSON.stringify(finalResult.body));
  paths.push(`Rooms/${final.roomId}`, `Tenants/${final.tenantId}`, `Contracts/${final.contractId}`,
    `ContractBillingSummaries/${final.contractId}`, `Invoices/${final.invoiceId}`,
    `InvoiceDetails/${final.invoiceId}_0`, `Notifications/${final.invoiceId}_OWNER`);
  const finalStored = (await db.collection("Invoices").doc(final.invoiceId).get()).data();
  assert.equal(finalStored.tenant_id, final.tenantId);
  assert.equal(finalStored.tenant_user_id, null);
  assert.equal(finalStored.total_amount, 1258064);
  assert.equal((await db.collection("InvoiceDetails").doc(`${final.invoiceId}_0`).get()).data().tenant_user_id, null);
  assert.equal((await db.collection("Notifications").doc(`${final.invoiceId}_TENANT`).get()).exists, false);
  assert.equal((await db.collection("ContractBillingSummaries").doc(final.contractId).get()).data().unpaid_invoice_count, 1);

  const paid = await call(`/api/billing/invoices/${final.invoiceId}/payments/cash`, owner.token, "POST", {
    paymentId: `unlinked-payment-${suffix}`, amount: final.amount,
    paidAt: "2026-12-29", note: "Thanh toán tất toán",
  });
  assert.equal(paid.status, 200, JSON.stringify(paid.body));
  paths.push(`PaymentTransactions/unlinked-payment-${suffix}`);
  const transaction = (await db.collection("PaymentTransactions").doc(`unlinked-payment-${suffix}`).get()).data();
  assert.equal(transaction.tenant_id, final.tenantId);
  assert.equal(transaction.tenant_user_id, null);
  assert.equal((await db.collection("Notifications").doc(`${final.invoiceId}_PAYMENT_unlinked-payment-${suffix}`).get()).exists, false);
  assert.equal((await db.collection("Invoices").doc(final.invoiceId).get()).data().invoice_status, "PAID");
  assert.equal((await db.collection("ContractBillingSummaries").doc(final.contractId).get()).data().unpaid_invoice_count, 0);
});

test("issue invoice validates all nine electricity/water calculation combinations", async () => {
  const electricityModes = ["BY_KWH", "BY_PERSON", "FIXED_PER_ROOM"];
  const waterModes = ["BY_M3", "BY_PERSON", "FIXED_PER_ROOM"];
  for (const electricityMode of electricityModes) for (const waterMode of waterModes) {
    const key = `${electricityMode}-${waterMode}-${Date.now()}-${Math.random().toString(16).slice(2, 6)}`;
    const roomId = `matrix-room-${key}`;
    const contractId = `matrix-contract-${key}`;
    const tenantId = `matrix-tenant-${key}`;
    const invoiceId = `${roomId}_202701`;
    const tenantUserId = `user-${tenant.uid}`;
    const periodStart = "2027-01-01T00:00:00.000Z";
    const periodEnd = "2027-01-31T00:00:00.000Z";
    await db.collection("Rooms").doc(roomId).set({ room_id: roomId, property_id: propertyId, room_status: "OCCUPIED" });
    await db.collection("Tenants").doc(tenantId).set({ tenant_id: tenantId, owner_id: owner.uid,
      user_id: tenantUserId, link_status: "LINKED" });
    await db.collection("Contracts").doc(contractId).set({ contract_id: contractId,
      owner_id: owner.uid, property_id: propertyId, room_id: roomId, tenant_id: tenantId,
      representative_tenant_id: tenantId, contract_status: "ACTIVE",
      start_date: new Date("2026-12-01T00:00:00.000Z"), end_date: new Date("2027-12-31T00:00:00.000Z"),
      monthly_rent: 1000000, occupant_count: 3 });
    await db.collection("ContractBillingSummaries").doc(contractId).set({ contract_id: contractId,
      owner_id: owner.uid, initialized: true, schema_version: 2, unpaid_invoice_count: 0 });
    const details = [{ invoice_detail_id: `${invoiceId}_0`, fee_type: "RENT", description: "Tiền thuê",
      quantity: 1, unit_price: 1000000, amount: 1000000, monthly_rent_snapshot: 1000000,
      rent_calculation_method: "FULL_MONTH", rent_days: 31, rent_period_days: 31,
      rent_start_date: periodStart, rent_end_date: periodEnd }];
    async function addUtility(type, mode) {
      const electricity = type === "ELECTRICITY";
      const feeType = type;
      let quantity, unitPrice, unit, priceSource, utilityReadingId = null, utilityRateId = null;
      let previousReading = null, currentReading = null, personCount = null;
      if (mode === (electricity ? "BY_KWH" : "BY_M3")) {
        quantity = electricity ? 75 : 5;
        unitPrice = electricity ? 3800 : 20000;
        unit = electricity ? "kWh" : "m³";
        const compact = `${roomId}_202701_${type}`;
        const rateId = `matrix-rate-${key}-${type}`;
        utilityReadingId = compact;
        utilityRateId = rateId;
        previousReading = electricity ? 125 : 10;
        currentReading = electricity ? 200 : 15;
        priceSource = "UTILITY_RATE";
        await db.collection("UtilityReadings").doc(compact).set({ room_id: roomId,
          property_id: propertyId, billing_period: "01/2027", utility_type: type,
          reading_status: "CONFIRMED", unit, previous_reading: previousReading,
          current_reading: currentReading });
        await db.collection("UtilityRates").doc(rateId).set({ utility_type: type,
          property_id: propertyId, unit, unit_price: unitPrice,
          effective_from: new Date("2027-01-01T00:00:00.000Z"), effective_to: null });
        paths.push(`UtilityReadings/${compact}`, `UtilityRates/${rateId}`);
      } else if (mode === "BY_PERSON") {
        quantity = personCount = 3;
        unitPrice = electricity ? 100000 : 50000;
        unit = "người";
        priceSource = "OWNER_INVOICE_INPUT";
      } else {
        quantity = 1;
        unitPrice = electricity ? 120000 : 80000;
        unit = "tháng";
        priceSource = "OWNER_INVOICE_INPUT";
      }
      const id = `${invoiceId}_${type}`;
      details.push({ invoice_detail_id: id, fee_type: type, description: electricity ? "Tiền điện" : "Tiền nước",
        quantity, unit_price: unitPrice, amount: quantity * unitPrice,
        utility_price_source: priceSource, utility_reading_id: utilityReadingId,
        utility_rate_id: utilityRateId, previous_reading: previousReading,
        current_reading: currentReading, unit, person_count: personCount });
    }
    await addUtility("ELECTRICITY", electricityMode);
    await addUtility("WATER", waterMode);
    const totalAmount = details.reduce((sum, line) => sum + line.amount, 0);
    const body = { invoiceId, propertyId, invoice: { invoice_id: invoiceId, invoice_type: "REGULAR",
      property_id: propertyId, room_id: roomId, contract_id: contractId, tenant_id: tenantId,
      tenant_user_id: tenantUserId, billing_period: "01/2027", period_start: periodStart,
      period_end: periodEnd, due_date: "2027-02-05T00:00:00.000Z", monthly_rent_snapshot: 1000000,
      total_amount: totalAmount, property_name: "TQB", room_code: roomId, tenant_name: "Tenant",
      rent_calculation_method: "FULL_MONTH", rent_days: 31, rent_period_days: 31,
      rent_start_date: periodStart, rent_end_date: periodEnd,
      electricity_billing_mode: electricityMode, water_billing_mode: waterMode,
      electricity_person_count: electricityMode === "BY_PERSON" ? 3 : null,
      water_person_count: waterMode === "BY_PERSON" ? 3 : null }, details };
    paths.push(`Rooms/${roomId}`, `Tenants/${tenantId}`, `Contracts/${contractId}`,
      `ContractBillingSummaries/${contractId}`, `Invoices/${invoiceId}`,
      ...details.map((line) => `InvoiceDetails/${line.invoice_detail_id}`),
      `Notifications/${invoiceId}_OWNER`, `Notifications/${invoiceId}_TENANT`);
    const result = await call("/api/billing/invoices", owner.token, "POST", body);
    assert.equal(result.status, 200, `${electricityMode}/${waterMode}: ${JSON.stringify(result.body)}`);
    assert.equal((await db.collection("Invoices").doc(invoiceId).get()).data().total_amount, totalAmount);
  }
});

test("issue invoice validates an Owner-scoped recurring service source", async () => {
  const suffix = `${Date.now()}-${Math.random().toString(16).slice(2, 8)}`;
  const roomId = `service-room-${suffix}`;
  const contractId = `service-contract-${suffix}`;
  const tenantId = `service-tenant-${suffix}`;
  const invoiceId = `${roomId}_202612`;
  const serviceId = `service-${suffix}`;
  const applicationId = `application-${suffix}`;
  const tenantUserId = `user-${tenant.uid}`;
  const start = "2026-12-01T00:00:00.000Z";
  const end = "2026-12-31T00:00:00.000Z";
  await db.collection("Rooms").doc(roomId).set({ room_id: roomId, property_id: propertyId, room_status: "OCCUPIED" });
  await db.collection("Tenants").doc(tenantId).set({ tenant_id: tenantId, owner_id: owner.uid,
    user_id: tenantUserId, link_status: "LINKED" });
  await db.collection("Contracts").doc(contractId).set({ contract_id: contractId,
    owner_id: owner.uid, property_id: propertyId, room_id: roomId, tenant_id: tenantId,
    representative_tenant_id: tenantId, contract_status: "ACTIVE",
    start_date: new Date(start), end_date: new Date("2027-12-31T00:00:00.000Z"), monthly_rent: 1000 });
  await db.collection("ContractBillingSummaries").doc(contractId).set({ contract_id: contractId,
    owner_id: owner.uid, initialized: true, schema_version: 2, unpaid_invoice_count: 0 });
  await db.collection("Services").doc(serviceId).set({ owner_id: owner.uid, service_name: "Internet",
    pricing_type: "FIXED", price: 250, unit: "tháng", service_status: "ACTIVE",
    scope_type: "SELECTED_ROOMS", room_ids: [roomId], property_ids: [] });
  await db.collection("AppliedServices").doc(applicationId).set({ service_id: serviceId,
    property_id: propertyId, room_id: roomId, price: 275, effective_from: new Date(start), effective_to: null });
  paths.push(`Rooms/${roomId}`, `Tenants/${tenantId}`, `Contracts/${contractId}`,
    `ContractBillingSummaries/${contractId}`, `Services/${serviceId}`, `AppliedServices/${applicationId}`);
  const rent = { invoice_detail_id: `${invoiceId}_0`, fee_type: "RENT", description: "Tiền thuê",
    quantity: 1, unit_price: 1000, amount: 1000, monthly_rent_snapshot: 1000,
    rent_calculation_method: "FULL_MONTH", rent_days: 31, rent_period_days: 31,
    rent_start_date: start, rent_end_date: end };
  const service = { invoice_detail_id: `${invoiceId}_SERVICE_${serviceId}`, fee_type: "SERVICE",
    description: "Internet", quantity: 1, unit_price: 275, amount: 275, service_id: serviceId,
    applied_service_id: applicationId, unit: "tháng" };
  const body = { invoiceId, propertyId, invoice: { invoice_id: invoiceId, invoice_type: "REGULAR",
    property_id: propertyId, room_id: roomId, contract_id: contractId, tenant_id: tenantId,
    tenant_user_id: tenantUserId, billing_period: "12/2026", period_start: start, period_end: end,
    due_date: "2027-01-05T00:00:00.000Z", monthly_rent_snapshot: 1000, total_amount: 1275,
    property_name: "TQB", room_code: roomId, tenant_name: "Tenant",
    rent_calculation_method: "FULL_MONTH", rent_days: 31, rent_period_days: 31,
    rent_start_date: start, rent_end_date: end, electricity_billing_mode: "BY_KWH",
    water_billing_mode: "BY_M3" }, details: [rent, service] };
  const response = await call("/api/billing/invoices", owner.token, "POST", body);
  assert.equal(response.status, 200, JSON.stringify(response.body));
  paths.push(`Invoices/${invoiceId}`, `InvoiceDetails/${invoiceId}_0`,
    `InvoiceDetails/${service.invoice_detail_id}`, `Notifications/${invoiceId}_OWNER`,
    `Notifications/${invoiceId}_TENANT`);
  assert.equal((await db.collection("Invoices").doc(invoiceId).get()).data().total_amount, 1275);
  assert.equal((await db.collection("InvoiceDetails").doc(service.invoice_detail_id).get()).data().owner_id, owner.uid);
});

test("invoice issue rejects forged total and tenant/Manager attempts", async () => {
  const body = { invoiceId: "x_202612", propertyId, invoice: { invoice_id: "x_202612", invoice_type: "REGULAR",
    property_id: propertyId, room_id: "x", contract_id: "x", tenant_id: "x", tenant_user_id: "x",
    billing_period: "12/2026", period_start: "2026-12-01T00:00:00.000Z",
    period_end: "2026-12-31T00:00:00.000Z", due_date: "2027-01-05T00:00:00.000Z",
    monthly_rent_snapshot: 10, total_amount: 9, rent_calculation_method: "FULL_MONTH",
    rent_days: 31, rent_period_days: 31, rent_start_date: "2026-12-01T00:00:00.000Z",
    rent_end_date: "2026-12-31T00:00:00.000Z", electricity_billing_mode: "BY_KWH",
    water_billing_mode: "BY_M3" }, details: [] };
  assert.equal((await call("/api/billing/invoices", tenant.token, "POST", body)).status, 403);
  assert.equal((await call("/api/billing/invoices", manager.token, "POST", body)).status, 403);
});

test("assigned Manager with bills permission can issue only inside assigned property", async () => {
  const assignment = db.collection("ManagerAssignments").doc(manager.uid);
  await assignment.set({ firebase_uid: manager.uid, user_id: `business-${manager.uid}`,
    owner_id: owner.uid, status: "ACTIVE", account_status: "ACTIVE",
    property_ids: [propertyId], permissions: ["bills"] });
  await assignment.collection("properties").doc(propertyId).set({
    property_id: propertyId, owner_id: owner.uid,
  });
  paths.push(`ManagerAssignments/${manager.uid}/properties/${propertyId}`,
    `ManagerAssignments/${manager.uid}`);

  const suffix = `${Date.now()}`;
  const roomId = `manager-issue-room-${suffix}`;
  const contractId = `manager-issue-contract-${suffix}`;
  const tenantId = `manager-issue-tenant-${suffix}`;
  const invoiceId = `${roomId}_202702`;
  const tenantUserId = `user-${tenant.uid}`;
  const periodStart = "2027-02-01T00:00:00.000Z";
  const periodEnd = "2027-02-28T00:00:00.000Z";
  await db.collection("Rooms").doc(roomId).set({ room_id: roomId, property_id: propertyId, room_status: "OCCUPIED" });
  await db.collection("Tenants").doc(tenantId).set({ tenant_id: tenantId, owner_id: owner.uid,
    user_id: tenantUserId, link_status: "LINKED" });
  await db.collection("Contracts").doc(contractId).set({ contract_id: contractId,
    owner_id: owner.uid, property_id: propertyId, room_id: roomId, tenant_id: tenantId,
    representative_tenant_id: tenantId, contract_status: "ACTIVE",
    start_date: new Date("2027-01-01T00:00:00.000Z"), end_date: new Date("2027-12-31T00:00:00.000Z"),
    monthly_rent: 900000 });
  await db.collection("ContractBillingSummaries").doc(contractId).set({ contract_id: contractId,
    owner_id: owner.uid, initialized: true, schema_version: 2, unpaid_invoice_count: 0 });
  paths.push(`Rooms/${roomId}`, `Tenants/${tenantId}`, `Contracts/${contractId}`,
    `ContractBillingSummaries/${contractId}`, `Invoices/${invoiceId}`,
    `InvoiceDetails/${invoiceId}_0`, `Notifications/${invoiceId}_OWNER`,
    `Notifications/${invoiceId}_TENANT`);
  const line = { invoice_detail_id: `${invoiceId}_0`, fee_type: "RENT", description: "Tiền thuê",
    quantity: 1, unit_price: 900000, amount: 900000, monthly_rent_snapshot: 900000,
    rent_calculation_method: "FULL_MONTH", rent_days: 28, rent_period_days: 28,
    rent_start_date: periodStart, rent_end_date: periodEnd };
  const body = { invoiceId, propertyId, invoice: { invoice_id: invoiceId, invoice_type: "REGULAR",
    property_id: propertyId, room_id: roomId, contract_id: contractId, tenant_id: tenantId,
    tenant_user_id: tenantUserId, billing_period: "02/2027", period_start: periodStart,
    period_end: periodEnd, due_date: "2027-03-05T00:00:00.000Z", monthly_rent_snapshot: 900000,
    total_amount: 900000, property_name: "TQB", room_code: roomId, tenant_name: "Tenant",
    rent_calculation_method: "FULL_MONTH", rent_days: 28, rent_period_days: 28,
    rent_start_date: periodStart, rent_end_date: periodEnd,
    electricity_billing_mode: "BY_KWH", water_billing_mode: "BY_M3" }, details: [line] };
  const allowed = await call("/api/billing/invoices", manager.token, "POST", body);
  assert.equal(allowed.status, 200, JSON.stringify(allowed.body));

  const outside = { ...body, propertyId: `outside-${suffix}`, invoice: {
    ...body.invoice, invoice_id: `other_${invoiceId}`, property_id: `outside-${suffix}`,
  } };
  assert.equal((await call("/api/billing/invoices", manager.token, "POST", outside)).status, 403);
});
