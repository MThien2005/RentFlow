const assert = require("node:assert/strict");
const { randomUUID } = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const { Timestamp } = require("firebase-admin/firestore");
const { PDFDocument } = require("pdf-lib");
const fontkit = require("@pdf-lib/fontkit");
const { analyzePdf } = require("../src/services/contract-document.service");
const { after, before, test } = require("node:test");

if (process.env.FIREBASE_PROJECT_ID !== "demo-rentflow" ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error("Contract API tests require the demo-rentflow Auth and Firestore emulators.");
}

const { auth, db } = require("../src/config/firebase");
const app = require("../src/app");
const password = "Hybrid-contract-test-42!";
const users = [];
const paths = [];
let server;
let baseUrl;
let owner;
let otherOwner;
let manager;
let tenant;
let lockedOwner;
let propertyId;
let editContractId;
let editRaceContractId;
let editLegacyContractId;

async function createUser(key, role, status = "ACTIVE") {
  const email = `${key}-${Date.now()}-${Math.random().toString(16).slice(2)}@example.invalid`;
  const account = await auth.createUser({ email, password, emailVerified: true });
  users.push(account.uid);
  await db.collection("AuthUidMappings").doc(account.uid).set({
    user_document_id: `user-doc-${account.uid}`, user_id: `business-${account.uid}`,
  });
  await db.collection("Users").doc(`user-doc-${account.uid}`).set({
    user_id: `business-${account.uid}`, firebase_uid: account.uid,
    full_name: key, email, role, account_status: status,
  });
  paths.push(`AuthUidMappings/${account.uid}`, `Users/user-doc-${account.uid}`);
  const tokenResponse = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    { method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({ email, password, returnSecureToken: true }) },
  );
  assert.equal(tokenResponse.status, 200);
  return { uid: account.uid, token: (await tokenResponse.json()).idToken };
}

async function call(path, token, method = "GET", body) {
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      ...(token ? { authorization: `Bearer ${token}` } : {}),
      ...(body === undefined ? {} : { "content-type": "application/json" }),
    },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  return { status: response.status, body: await response.json() };
}

async function createContractPdfRequest(contractId, token) {
  const document = await PDFDocument.create();
  document.registerFontkit(fontkit);
  const font = await document.embedFont(fs.readFileSync(path.join(__dirname, "../src/assets/RentFlowVietnamese.ttf")), { subset: true });
  const page = document.addPage([595, 842]);
  page.drawText("BÊN B - THÔNG TIN NGƯỜI THUÊ", { x: 48, y: 730, size: 12, font });
  page.drawText("Họ và tên người thuê: .......................................", { x: 48, y: 690, size: 12, font });
  page.drawText("Số phòng: .......................................", { x: 48, y: 655, size: 12, font });
  const form = new FormData();
  form.append("template", new Blob([await document.save()], { type: "application/pdf" }), "template.pdf");
  return fetch(`${baseUrl}/api/contracts/${contractId}/documents/generate`, {
    method: "POST",
    headers: { authorization: `Bearer ${token}` },
    body: form,
  });
}

function contractData(ownerId, roomId, tenantId, status = "ACTIVE") {
  const start = new Date(Date.now() - 30 * 86400000);
  return {
    owner_id: ownerId, property_id: propertyId, room_id: roomId, tenant_id: tenantId,
    representative_tenant_id: tenantId, contract_status: status,
    start_date: start, move_in_date: start, end_date: new Date(Date.now() + 300 * 86400000),
    move_out_date: null, monthly_rent: 3000000, deposit_amount: 1000000,
    note: "", created_by: ownerId, created_at: new Date(), signed_at: new Date(), updated_at: new Date(),
  };
}

async function seedContract(id, { withPaidInvoice = false, withUnpaidInvoice = false, draft = false, finalSettlement = false, unlinkedTenant = false } = {}) {
  const roomId = `room-${id}`;
  const tenantId = `tenant-${id}`;
  await db.collection("Rooms").doc(roomId).set({ property_id: propertyId, room_number: id, room_status: "OCCUPIED" });
  await db.collection("Tenants").doc(tenantId).set({
    tenant_id: tenantId, owner_id: owner.uid,
    user_id: unlinkedTenant ? null : `user-doc-${tenant.uid}`,
    link_status: unlinkedTenant ? "UNLINKED" : "LINKED", full_name: "Demo Tenant",
  });
  await db.collection("Contracts").doc(id).set(contractData(owner.uid, roomId, tenantId));
  await db.collection("ContractRoomLocks").doc(roomId).set({
    owner_id: owner.uid, property_id: propertyId, room_id: roomId, contract_id: id,
  });
  const unpaidCount = withUnpaidInvoice ? 1 : 0;
  await db.collection("ContractBillingSummaries").doc(id).set({
    contract_id: id, owner_id: owner.uid, unpaid_invoice_count: unpaidCount,
    initialized: true, schema_version: 2, updated_at: new Date(),
    last_operation_type: "MIGRATION", last_operation_id: id, last_invoice_id: "",
  });
  paths.push(`Rooms/${roomId}`, `Tenants/${tenantId}`, `Contracts/${id}`,
    `ContractRoomLocks/${roomId}`, `ContractBillingSummaries/${id}`);
  if (withPaidInvoice || withUnpaidInvoice || draft) {
    const invoiceId = `invoice-${id}`;
    const status = draft ? "DRAFT" : withUnpaidInvoice ? "UNPAID" : "PAID";
    const total = 1000;
    const paid = status === "PAID" ? total : 0;
    await db.collection("Invoices").doc(invoiceId).set({
      invoice_id: invoiceId, owner_id: owner.uid, property_id: propertyId,
      room_id: roomId, tenant_id: tenantId, contract_id: id,
      billing_period: "12/2026", invoice_type: finalSettlement ? "FINAL_SETTLEMENT" : "REGULAR",
      ...(finalSettlement ? { final_settlement_contract_id: id, final_settlement_move_out_date: new Date() } : {}),
      invoice_status: status,
      total_amount: total, paid_amount: paid, remaining_amount: total - paid,
    });
    paths.push(`Invoices/${invoiceId}`);
    if (status === "PAID") {
      const paymentId = `payment-${id}`;
      await db.collection("PaymentTransactions").doc(paymentId).set({
        transaction_id: paymentId, invoice_id: invoiceId, contract_id: id,
        owner_id: owner.uid, property_id: propertyId, room_id: roomId,
        tenant_id: tenantId, billing_period: "12/2026", amount: total,
        transaction_status: "SUCCESS", payment_method: "CASH", confirmed_by: owner.uid,
      });
      paths.push(`PaymentTransactions/${paymentId}`);
    }
  }
  return { id, roomId, tenantId };
}

const draft = (overrides = {}) => ({
  moveOutDate: new Date().toISOString().slice(0, 10),
  reason: "Kết thúc theo thỏa thuận", note: "",
  depositReceivedAmount: 1000000, depositDeductionAmount: 100000,
  depositDeductionReason: "Chi phí đã thống nhất", depositRefundConfirmed: true,
  settlementNote: "Đã hoàn tiền", finalInvoiceDecision: "NO_ADDITIONAL_INVOICE",
  finalInvoiceId: null, ...overrides,
});
const deletionRequest = { reason: "Hợp đồng kết thúc, lưu hồ sơ theo yêu cầu Owner." };

before(async () => {
  owner = await createUser("hybrid-owner", "OWNER");
  otherOwner = await createUser("hybrid-other-owner", "OWNER");
  manager = await createUser("hybrid-manager", "MANAGER");
  tenant = await createUser("hybrid-tenant", "TENANT");
  lockedOwner = await createUser("hybrid-locked-owner", "OWNER", "SUSPENDED");
  propertyId = `hybrid-property-${owner.uid}`;
  await db.collection("Properties").doc(propertyId).set({ owner_id: owner.uid, property_name: "Hybrid Demo" });
  paths.push(`Properties/${propertyId}`);
  await db.collection("ManagerAssignments").doc(manager.uid).set({
    owner_id: owner.uid, firebase_uid: manager.uid, user_id: `business-${manager.uid}`,
    property_ids: [propertyId], permissions: ["contracts"], status: "ACTIVE", account_status: "ACTIVE",
  });
  await db.collection("ManagerAssignments").doc(manager.uid).collection("properties").doc(propertyId).set({
    owner_id: owner.uid, property_id: propertyId,
  });
  paths.push(`ManagerAssignments/${manager.uid}`, `ManagerAssignments/${manager.uid}/properties/${propertyId}`);

  await seedContract("hybrid-paid", { withPaidInvoice: true });
  await seedContract("hybrid-final", { withPaidInvoice: true, finalSettlement: true });
  await seedContract("hybrid-unpaid", { withUnpaidInvoice: true });
  await seedContract("hybrid-draft", { draft: true });
  await seedContract("hybrid-concurrent");
  await seedContract("hybrid-unlinked", { unlinkedTenant: true });
  editContractId = `hybrid-edit-${randomUUID()}`;
  await seedContract(editContractId, { withPaidInvoice: true });
  editRaceContractId = `hybrid-edit-race-${randomUUID()}`;
  await seedContract(editRaceContractId);
  editLegacyContractId = `hybrid-edit-legacy-${randomUUID()}`;
  await seedContract(editLegacyContractId, { withPaidInvoice: true });
  await db.doc(`Contracts/${editLegacyContractId}`).update({
    end_date: Timestamp.fromDate(new Date("2027-12-28T17:00:00.000Z")),
  });

  server = app.listen(0, "127.0.0.1");
  await new Promise((resolve) => server.once("listening", resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  if (server) await new Promise((resolve) => server.close(resolve));
  for (const path of paths.reverse()) await db.doc(path).delete().catch(() => {});
  for (const uid of users) await auth.deleteUser(uid).catch(() => {});
});

test("Owner receives a server-verified preview with paid invoice history", async () => {
  const result = await call("/api/contracts/hybrid-paid/termination-preview", owner.token);
  assert.equal(result.status, 200);
  assert.equal(result.body.data.canTerminate, true);
  assert.equal(result.body.data.invoices[0].status, "PAID");
  assert.equal(result.body.data.contract.ownerId, owner.uid);
  assert.equal(Object.hasOwn(result.body.data.tenant, "phone"), false);
});

test("registered contract PDF route returns contract-scoped output only to its Owner", async () => {
  await seedContract("hybrid-pdf");
  const before = await db.doc("Contracts/hybrid-pdf").get();
  const response = await createContractPdfRequest("hybrid-pdf", owner.token);
  assert.equal(response.status, 200);
  assert.match(response.headers.get("content-type"), /application\/pdf/);
  assert.equal(response.headers.get("cache-control"), "no-store, private");
  const fieldStatuses = JSON.parse(Buffer.from(
    response.headers.get("x-rentflow-pdf-field-statuses"), "base64url",
  ).toString("utf8"));
  assert.equal(fieldStatuses.tenant_name, "filled");
  assert.equal(fieldStatuses.room_code, "filled");
  const output = Buffer.from(await response.arrayBuffer());
  const text = (await analyzePdf(output)).items.map((item) => item.str).join(" ");
  assert.match(text, /Demo Tenant/);
  assert.match(text, /hybrid-pdf/);
  assert.deepEqual((await db.doc("Contracts/hybrid-pdf").get()).data(), before.data());

  assert.equal((await createContractPdfRequest("hybrid-pdf", otherOwner.token)).status, 404);
  assert.equal((await createContractPdfRequest("hybrid-pdf", manager.token)).status, 403);
  assert.equal((await createContractPdfRequest("hybrid-pdf", tenant.token)).status, 403);
});

test("active room rent is served through an Owner and Manager scoped Backend read", async () => {
  const path = `/api/contracts/properties/${propertyId}/active-room-rents`;
  const ownerResult = await call(path, owner.token);
  assert.equal(ownerResult.status, 200, JSON.stringify(ownerResult.body));
  assert.ok(ownerResult.body.data.some((item) =>
    item.roomId === "room-hybrid-paid" && item.monthlyRent === 3000000));

  const managerResult = await call(path, manager.token);
  assert.equal(managerResult.status, 200, JSON.stringify(managerResult.body));
  assert.ok(managerResult.body.data.some((item) => item.roomId === "room-hybrid-paid"));

  assert.equal((await call(path, tenant.token)).status, 403);
  assert.equal((await call(path, otherOwner.token)).status, 403);
});

test("Owner edits active contract terms atomically without rewriting issued invoices", async () => {
  const ref = db.doc(`Contracts/${editContractId}`);
  const before = (await ref.get()).data();
  const nextEndDate = new Date(Date.now() + 400 * 86400000).toISOString().slice(0, 10);
  const body = {
    endDate: nextEndDate,
    monthlyRent: 3500000,
    note: "Điều chỉnh giá thuê cho kỳ tiếp theo.",
    expected: {
      endDate: before.end_date.toDate().toISOString().slice(0, 10),
      monthlyRent: before.monthly_rent,
      note: before.note || "",
    },
  };
  const result = await call(`/api/contracts/${editContractId}/terms`, owner.token, "PATCH", body);
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal((await ref.get()).get("monthly_rent"), 3500000);
  assert.equal((await ref.get()).get("note"), body.note);
  assert.equal((await db.doc(`Invoices/invoice-${editContractId}`).get()).get("total_amount"), 1000);
  const auditQuery = await db.collection("ContractTermsAudits").where("contract_id", "==", editContractId).get();
  assert.equal(auditQuery.size, 1);
  paths.push(...auditQuery.docs.map((doc) => doc.ref.path));

  const retry = await call(`/api/contracts/${editContractId}/terms`, owner.token, "PATCH", body);
  assert.equal(retry.status, 200, JSON.stringify(retry.body));
  assert.equal(retry.body.data.idempotent, true);
  assert.equal((await db.collection("ContractTermsAudits").where("contract_id", "==", editContractId).get()).size, 1);

  const stale = await call(`/api/contracts/${editContractId}/terms`, owner.token, "PATCH", {
    ...body,
    expected: { ...body.expected, monthlyRent: 2900000 },
  });
  assert.equal(stale.status, 409);
  assert.equal((await ref.get()).get("monthly_rent"), 3500000);
});

test("legacy contract date stored at Vietnam midnight is editable using the displayed date", async () => {
  const ref = db.doc(`Contracts/${editLegacyContractId}`);
  const before = (await ref.get()).data();
  assert.equal(before.end_date.toDate().toISOString(), "2027-12-28T17:00:00.000Z");
  assert.equal(Object.hasOwn(before, "version"), false);
  assert.equal(Object.hasOwn(before, "revision"), false);

  const body = {
    endDate: "2027-12-30",
    monthlyRent: 10000,
    note: before.note || "",
    expected: {
      endDate: "2027-12-29",
      monthlyRent: before.monthly_rent,
      note: before.note || "",
    },
  };
  const result = await call(
    `/api/contracts/${editLegacyContractId}/terms`, owner.token, "PATCH", body,
  );
  assert.equal(result.status, 200, JSON.stringify(result.body));
  const after = (await ref.get()).data();
  assert.equal(after.monthly_rent, 10000);
  assert.equal(after.end_date.toDate().toISOString(), "2027-12-29T17:00:00.000Z");
  assert.equal((await db.doc(`Invoices/invoice-${editLegacyContractId}`).get()).get("total_amount"), 1000);
  const audits = await db.collection("ContractTermsAudits")
    .where("contract_id", "==", editLegacyContractId).get();
  assert.equal(audits.size, 1);
  paths.push(...audits.docs.map((doc) => doc.ref.path));
});

test("contract term updates reject Manager, foreign Owner, and ended contract", async () => {
  const current = (await db.doc("Contracts/hybrid-unpaid").get()).data();
  const body = {
    endDate: new Date(Date.now() + 365 * 86400000).toISOString().slice(0, 10),
    monthlyRent: 3000000,
    note: "",
    expected: {
      endDate: current.end_date.toDate().toISOString().slice(0, 10),
      monthlyRent: current.monthly_rent,
      note: current.note || "",
    },
  };
  assert.equal((await call("/api/contracts/hybrid-unpaid/terms", manager.token, "PATCH", body)).status, 403);
  assert.equal((await call("/api/contracts/hybrid-unpaid/terms", otherOwner.token, "PATCH", body)).status, 404);
  await db.doc("Contracts/hybrid-expired-edit").set({
    ...contractData(owner.uid, "expired-room", "expired-tenant", "ENDED"),
    end_date: new Date(Date.now() - 86400000),
  });
  paths.push("Contracts/hybrid-expired-edit");
  const expired = await call("/api/contracts/hybrid-expired-edit/terms", owner.token, "PATCH", body);
  assert.equal(expired.status, 409);
});

test("concurrent edits use optimistic concurrency and keep one atomic audit", async () => {
  const ref = db.doc(`Contracts/${editRaceContractId}`);
  const before = (await ref.get()).data();
  const expected = {
    endDate: before.end_date.toDate().toISOString().slice(0, 10),
    monthlyRent: before.monthly_rent,
    note: before.note || "",
  };
  const requestFor = (monthlyRent) => ({
    endDate: new Date(Date.now() + 420 * 86400000).toISOString().slice(0, 10),
    monthlyRent,
    note: `Concurrent edit ${monthlyRent}`,
    expected,
  });
  const responses = await Promise.all([
    call(`/api/contracts/${editRaceContractId}/terms`, owner.token, "PATCH", requestFor(4100000)),
    call(`/api/contracts/${editRaceContractId}/terms`, owner.token, "PATCH", requestFor(4200000)),
  ]);
  assert.deepEqual(responses.map((item) => item.status).sort(), [200, 409]);
  const audits = await db.collection("ContractTermsAudits").where("contract_id", "==", editRaceContractId).get();
  assert.equal(audits.size, 1);
  paths.push(...audits.docs.map((doc) => doc.ref.path));
});

test("Owner termination atomically records deposit, ends contract, releases room and lock, and notifies Tenant", async () => {
  const result = await call("/api/contracts/hybrid-paid/terminate", owner.token, "POST", draft());
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal(result.body.data.alreadyTerminated, false);
  assert.equal((await db.doc("Contracts/hybrid-paid").get()).get("contract_status"), "ENDED");
  assert.equal((await db.doc("Rooms/room-hybrid-paid").get()).get("room_status"), "AVAILABLE");
  assert.equal((await db.doc("ContractRoomLocks/room-hybrid-paid").get()).get("contract_id"), null);
  const contract = (await db.doc("Contracts/hybrid-paid").get()).data();
  assert.equal(contract.deposit_settlement.refund_amount, 900000);
  assert.equal(contract.terminated_by, owner.uid);
  const notification = (await db.doc("Notifications/hybrid-paid_CONTRACT_TERMINATED").get()).data();
  assert.equal(notification.contract_id, "hybrid-paid");
  assert.equal(notification.recipient_user_id, `user-doc-${tenant.uid}`);
  paths.push("Notifications/hybrid-paid_CONTRACT_TERMINATED");
});

test("Owner can terminate an unlinked Tenant profile without creating a Tenant account notification", async () => {
  const preview = await call("/api/contracts/hybrid-unlinked/termination-preview", owner.token);
  assert.equal(preview.status, 200, JSON.stringify(preview.body));
  assert.equal(preview.body.data.canTerminate, true);
  const result = await call("/api/contracts/hybrid-unlinked/terminate", owner.token, "POST", draft());
  assert.equal(result.status, 200, JSON.stringify(result.body));
  const contract = (await db.doc("Contracts/hybrid-unlinked").get()).data();
  assert.equal(contract.contract_status, "ENDED");
  assert.equal((await db.doc("Rooms/room-hybrid-unlinked").get()).get("room_status"), "AVAILABLE");
  assert.equal((await db.doc("Notifications/hybrid-unlinked_CONTRACT_TERMINATED").get()).exists, false);
});

test("Owner can link only a paid final-settlement invoice for the same contract", async () => {
  const result = await call("/api/contracts/hybrid-final/terminate", owner.token, "POST", draft({
    finalInvoiceDecision: "FINAL_INVOICE_ISSUED",
    finalInvoiceId: "invoice-hybrid-final",
  }));
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal((await db.doc("Contracts/hybrid-final").get()).get("deposit_settlement.final_invoice_id"), "invoice-hybrid-final");
  assert.equal((await db.doc("Invoices/invoice-hybrid-final").get()).get("total_amount"), 1000);
  paths.push("Notifications/hybrid-final_CONTRACT_TERMINATED");
});

test("same request retries idempotently while conflicting repeat does not alter settlement", async () => {
  const [first, retry] = await Promise.all([
    call("/api/contracts/hybrid-concurrent/terminate", owner.token, "POST", draft()),
    call("/api/contracts/hybrid-concurrent/terminate", owner.token, "POST", draft()),
  ]);
  assert.equal(first.status, 200, JSON.stringify(first.body));
  assert.equal(retry.status, 200, JSON.stringify(retry.body));
  assert.equal((await db.doc("Contracts/hybrid-concurrent").get()).get("contract_status"), "ENDED");
  assert.equal((await db.doc("Notifications/hybrid-concurrent_CONTRACT_TERMINATED").get()).exists, true);
  paths.push("Notifications/hybrid-concurrent_CONTRACT_TERMINATED");
  const conflicting = await call("/api/contracts/hybrid-concurrent/terminate", owner.token, "POST", draft({ reason: "Lý do khác" }));
  assert.equal(conflicting.status, 409);
  assert.equal(conflicting.body.error.code, "CONTRACT_ALREADY_TERMINATED");
});

test("termination cancels only unused invitations for the ended contract and preserves request audit", async () => {
  await seedContract("hybrid-invite-revoke", { unlinkedTenant: true });
  const invitationId = `invite-${Date.now()}`;
  await db.doc(`TenantLinkInvitations/${invitationId}`).set({
    owner_id: owner.uid, tenant_id: "tenant-hybrid-invite-revoke", contract_id: "hybrid-invite-revoke", status: "CLAIMED",
  });
  await db.doc(`TenantLinkInvitations/${invitationId}/requests/${tenant.uid}`).set({ firebase_uid: tenant.uid, status: "PENDING" });
  paths.push(`TenantLinkInvitations/${invitationId}`, `TenantLinkInvitations/${invitationId}/requests/${tenant.uid}`);
  const legacyInviteId = `legacy-invite-${Date.now()}`;
  await db.doc(`Contracts/another-active-${legacyInviteId}`).set({
    owner_id: owner.uid, property_id: propertyId, room_id: `room-${legacyInviteId}`,
    tenant_id: "tenant-hybrid-invite-revoke", contract_status: "ACTIVE",
    end_date: new Date(Date.now() + 86400000),
  });
  await db.doc(`TenantLinkInvitations/${legacyInviteId}`).set({
    owner_id: owner.uid, tenant_id: "tenant-hybrid-invite-revoke", status: "PENDING",
  });
  paths.push(`Contracts/another-active-${legacyInviteId}`, `TenantLinkInvitations/${legacyInviteId}`);
  const result = await call("/api/contracts/hybrid-invite-revoke/terminate", owner.token, "POST", draft());
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal((await db.doc(`TenantLinkInvitations/${invitationId}`).get()).get("status"), "CANCELLED");
  assert.equal((await db.doc(`TenantLinkInvitations/${invitationId}/requests/${tenant.uid}`).get()).get("status"), "CANCELLED");
  assert.equal((await db.doc(`TenantLinkInvitations/${legacyInviteId}`).get()).get("status"), "PENDING");
});

test("expired dependency-free contract can be permanently deleted and its matching lock released", async () => {
  // Use a unique target so the audit assertion remains isolated when the
  // Emulator is intentionally kept alive across repeated regression runs.
  const seeded = await seedContract(`hybrid-delete-expired-${randomUUID()}`);
  const contractRef = db.doc(`Contracts/${seeded.id}`);
  await contractRef.update({ end_date: new Date(Date.now() - 86400000), deposit_settlement: {
    deposit_received_amount: 1000000, deduction_amount: 1000000,
    deduction_reason: "Đã đối trừ theo biên bản.", refund_amount: 0, refund_confirmed: false,
  } });
  const preview = await call(`/api/contracts/${seeded.id}/deletion-preview`, owner.token);
  assert.equal(preview.status, 200, JSON.stringify(preview.body));
  assert.equal(preview.body.data.canDelete, true);
  assert.equal(preview.body.data.action, "DELETED");
  const missingReason = await call(`/api/contracts/${seeded.id}/delete`, owner.token, "POST", {});
  assert.equal(missingReason.status, 400);
  const deleted = await call(`/api/contracts/${seeded.id}/delete`, owner.token, "POST", deletionRequest);
  assert.equal(deleted.status, 200, JSON.stringify(deleted.body));
  assert.equal(deleted.body.data.action, "DELETED");
  assert.equal((await contractRef.get()).exists, false);
  assert.equal((await db.doc(`ContractRoomLocks/${seeded.roomId}`).get()).exists, false);
  assert.equal((await db.doc(`Rooms/${seeded.roomId}`).get()).get("room_status"), "AVAILABLE");
  const audit = await db.collection("DataLifecycleAudits").where("target_id", "==", seeded.id).get();
  assert.equal(audit.size, 1);
  assert.equal(audit.docs[0].get("reason"), deletionRequest.reason);
  paths.push(`DataLifecycleAudits/${audit.docs[0].id}`);
  const retry = await call(`/api/contracts/${seeded.id}/delete`, owner.token, "POST", deletionRequest);
  assert.equal(retry.status, 200);
  assert.equal(retry.body.data.idempotent, true);
});

test("history-bearing expired contract is archived and financial history remains; unpaid blocks", async () => {
  const historical = await seedContract("hybrid-archive-expired", { withPaidInvoice: true });
  await db.doc(`Contracts/${historical.id}`).update({
    end_date: new Date(Date.now() - 86400000), deposit_settlement: { deposit_received_amount: 1000000, deduction_amount: 1000000, deduction_reason: "Đã đối trừ theo biên bản.", refund_amount: 0, refund_confirmed: false },
  });
  const preview = await call(`/api/contracts/${historical.id}/deletion-preview`, owner.token);
  assert.equal(preview.body.data.action, "ARCHIVED");
  const archived = await call(`/api/contracts/${historical.id}/delete`, owner.token, "POST", deletionRequest);
  assert.equal(archived.status, 200, JSON.stringify(archived.body));
  assert.equal(archived.body.data.action, "ARCHIVED");
  assert.equal((await db.doc(`Contracts/${historical.id}`).get()).get("archived"), true);
  assert.equal((await db.doc(`Invoices/invoice-${historical.id}`).get()).exists, true);
  assert.equal((await db.doc(`PaymentTransactions/payment-${historical.id}`).get()).exists, true);
  assert.equal((await db.doc(`DataLifecycleAudits/${archived.body.data.auditId}`).get()).get("reason"), deletionRequest.reason);

  const unpaid = await seedContract("hybrid-delete-unpaid", { withUnpaidInvoice: true });
  await db.doc(`Contracts/${unpaid.id}`).update({
    end_date: new Date(Date.now() - 86400000), deposit_settlement: { deposit_received_amount: 1000000, deduction_amount: 1000000, deduction_reason: "Đã đối trừ theo biên bản.", refund_amount: 0, refund_confirmed: false },
  });
  const blocked = await call(`/api/contracts/${unpaid.id}/delete`, owner.token, "POST", deletionRequest);
  assert.equal(blocked.status, 409);
  assert.equal((await db.doc(`Contracts/${unpaid.id}`).get()).exists, true);
  assert.equal((await db.doc(`Rooms/${unpaid.roomId}`).get()).get("room_status"), "OCCUPIED");
});

test("archiving an ended contract cancels its pending invitations and pending requests", async () => {
  const expired = await seedContract("hybrid-archive-pending-invite", { unlinkedTenant: true });
  await db.doc(`Contracts/${expired.id}`).update({
    end_date: new Date(Date.now() - 86400000),
    deposit_settlement: { deposit_received_amount: 1000000, deduction_amount: 1000000,
      deduction_reason: "Đã đối trừ theo biên bản.", refund_amount: 0, refund_confirmed: false },
  });
  const parallelContractId = `${expired.id}-parallel`;
  await db.doc(`Contracts/${parallelContractId}`).set({
    owner_id: owner.uid, tenant_id: expired.tenantId, property_id: propertyId,
    room_id: `${expired.roomId}-parallel`, contract_status: "ACTIVE",
    end_date: new Date(Date.now() + 90 * 86400000),
  });
  const parallelInvoiceId = `${parallelContractId}-unpaid-invoice`;
  await db.doc(`Invoices/${parallelInvoiceId}`).set({
    owner_id: owner.uid, tenant_id: expired.tenantId, property_id: propertyId,
    room_id: `${expired.roomId}-parallel`, contract_id: parallelContractId,
    invoice_status: "UNPAID", total_amount: 2500, paid_amount: 0, remaining_amount: 2500,
  });
  const invitationId = `ended-invite-${Date.now()}`;
  const legacyInvitationId = `legacy-active-invite-${Date.now()}`;
  const requestUid = tenant.uid;
  await db.doc(`TenantLinkInvitations/${invitationId}`).set({
    owner_id: owner.uid, tenant_id: expired.tenantId, contract_id: expired.id,
    status: "CLAIMED", expires_at: new Date(Date.now() + 86400000),
  });
  await db.doc(`TenantLinkInvitations/${invitationId}/requests/${requestUid}`).set({
    firebase_uid: requestUid, status: "PENDING",
  });
  await db.doc(`TenantLinkInvitations/${legacyInvitationId}`).set({
    owner_id: owner.uid, tenant_id: expired.tenantId, status: "PENDING",
  });
  paths.push(`Contracts/${parallelContractId}`, `Invoices/${parallelInvoiceId}`, `TenantLinkInvitations/${invitationId}`, `TenantLinkInvitations/${invitationId}/requests/${requestUid}`, `TenantLinkInvitations/${legacyInvitationId}`);
  const result = await call(`/api/contracts/${expired.id}/delete`, owner.token, "POST", deletionRequest);
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal(result.body.data.action, "ARCHIVED");
  assert.equal((await db.doc(`TenantLinkInvitations/${invitationId}`).get()).get("status"), "CANCELLED");
  assert.equal((await db.doc(`TenantLinkInvitations/${invitationId}/requests/${requestUid}`).get()).get("status"), "CANCELLED");
  assert.equal((await db.doc(`TenantLinkInvitations/${legacyInvitationId}`).get()).get("status"), "PENDING");
  assert.equal((await db.doc(`Tenants/${expired.tenantId}`).get()).exists, true);
});

test("active contract deletion is blocked and cross-owner or non-Owner deletion is denied", async () => {
  const active = await seedContract("hybrid-delete-active");
  assert.equal((await call(`/api/contracts/${active.id}/delete`, owner.token, "POST", deletionRequest)).status, 409);
  assert.equal((await call(`/api/contracts/${active.id}/delete`, manager.token, "POST", deletionRequest)).status, 403);
  assert.equal((await call(`/api/contracts/${active.id}/delete`, otherOwner.token, "POST", deletionRequest)).status, 404);
  assert.equal((await db.doc(`Contracts/${active.id}`).get()).get("contract_status"), "ACTIVE");
});

test("archiving an older contract never releases a room locked by a newer contract", async () => {
  const old = await seedContract("hybrid-old-room-contract", { withPaidInvoice: true });
  await db.doc(`Contracts/${old.id}`).update({ end_date: new Date(Date.now() - 86400000), deposit_settlement: { deposit_received_amount: 1000000, deduction_amount: 1000000, deduction_reason: "Đã đối trừ theo biên bản.", refund_amount: 0, refund_confirmed: false } });
  await db.doc("Contracts/hybrid-new-room-contract").set({
    owner_id: owner.uid, property_id: propertyId, room_id: old.roomId,
    tenant_id: `tenant-hybrid-new-room-contract`, contract_status: "ACTIVE",
    end_date: new Date(Date.now() + 86400000 * 30), deposit_amount: 0,
  });
  await db.doc(`ContractRoomLocks/${old.roomId}`).update({ contract_id: "hybrid-new-room-contract" });
  await db.doc(`Rooms/${old.roomId}`).update({ room_status: "OCCUPIED" });
  paths.push("Contracts/hybrid-new-room-contract");
  const result = await call(`/api/contracts/${old.id}/delete`, owner.token, "POST", deletionRequest);
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal(result.body.data.action, "ARCHIVED");
  assert.equal((await db.doc(`ContractRoomLocks/${old.roomId}`).get()).get("contract_id"), "hybrid-new-room-contract");
  assert.equal((await db.doc(`Rooms/${old.roomId}`).get()).get("room_status"), "OCCUPIED");
  assert.equal((await db.doc(`Contracts/${old.id}`).get()).get("archived"), true);
});

test("unpaid and DRAFT invoices block without partially changing contract, room or summary", async () => {
  for (const id of ["hybrid-unpaid", "hybrid-draft"]) {
    const preview = await call(`/api/contracts/${id}/termination-preview`, owner.token);
    assert.equal(preview.status, 200);
    assert.equal(preview.body.data.canTerminate, false);
    const result = await call(`/api/contracts/${id}/terminate`, owner.token, "POST", draft());
    assert.equal(result.status, 409);
    assert.notEqual((await db.doc(`Contracts/${id}`).get()).get("contract_status"), "ENDED");
    assert.equal((await db.doc(`Rooms/room-${id}`).get()).get("room_status"), "OCCUPIED");
  }
});

test("rejects missing token, invalid token, non-Owner roles, locked account and foreign contract", async () => {
  assert.equal((await call("/api/contracts/hybrid-unpaid/termination-preview")).status, 401);
  assert.equal((await call("/api/contracts/hybrid-unpaid/termination-preview", "invalid")).status, 401);
  assert.equal((await call("/api/contracts/hybrid-unpaid/terminate", manager.token, "POST", draft())).status, 403);
  assert.equal((await call("/api/contracts/hybrid-unpaid/terminate", tenant.token, "POST", draft())).status, 403);
  assert.equal((await call("/api/contracts/hybrid-unpaid/terminate", lockedOwner.token, "POST", draft())).status, 403);
  const foreign = await call("/api/contracts/hybrid-unpaid/termination-preview", otherOwner.token);
  assert.equal(foreign.status, 404);
  assert.equal((await db.doc("Contracts/hybrid-unpaid").get()).get("contract_status"), "ACTIVE");
});

test("rejects invalid date, forged fields and invalid deposit arithmetic", async () => {
  for (const body of [
    draft({ moveOutDate: "2026-02-30" }),
    draft({ depositReceivedAmount: 1, depositDeductionAmount: 2 }),
    { ...draft(), ownerId: otherOwner.uid },
    draft({ depositReceivedAmount: 100, depositDeductionAmount: 0, depositRefundConfirmed: false }),
  ]) {
    const result = await call("/api/contracts/hybrid-unpaid/terminate", owner.token, "POST", body);
    assert.equal(result.status, 400);
    assert.equal((await db.doc("Contracts/hybrid-unpaid").get()).get("contract_status"), "ACTIVE");
  }
});
