const assert = require("node:assert/strict");
const { createHash } = require("node:crypto");
const { after, before, test } = require("node:test");

if (process.env.FIREBASE_PROJECT_ID !== "demo-rentflow" || !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error("Lifecycle API tests require demo-rentflow Auth and Firestore emulators.");
}
const { auth, db } = require("../src/config/firebase");
const app = require("../src/app");
const users = [];
const paths = [];
let server, baseUrl, owner, manager, tenant, propertyId;

async function createUser(key, role) {
  const email = `${key}-${Date.now()}-${Math.random().toString(16).slice(2)}@example.invalid`;
  const account = await auth.createUser({ email, password: "Lifecycle-test-42!", emailVerified: true }); users.push(account.uid);
  await db.collection("AuthUidMappings").doc(account.uid).set({ user_document_id: `user-${account.uid}`, user_id: `business-${account.uid}` });
  await db.collection("Users").doc(`user-${account.uid}`).set({ user_id: `business-${account.uid}`, firebase_uid: account.uid, full_name: key, email, role, account_status: "ACTIVE" });
  paths.push(`AuthUidMappings/${account.uid}`, `Users/user-${account.uid}`);
  const response = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ email, password: "Lifecycle-test-42!", returnSecureToken: true }),
  });
  assert.equal(response.status, 200); return { uid: account.uid, userId: `user-${account.uid}`, token: (await response.json()).idToken };
}
async function call(path, user, method = "DELETE") {
  const response = await fetch(`${baseUrl}${path}`, { method, headers: { authorization: `Bearer ${user.token}` } });
  return { status: response.status, body: await response.json() };
}
before(async () => {
  owner = await createUser("lifecycle-owner", "OWNER"); manager = await createUser("lifecycle-manager", "MANAGER"); tenant = await createUser("lifecycle-tenant", "TENANT");
  propertyId = `lifecycle-property-${owner.uid}`;
  await db.collection("Properties").doc(propertyId).set({ owner_id: owner.uid, property_name: "Lifecycle", property_status: "ACTIVE" });
  paths.push(`Properties/${propertyId}`);
  await db.collection("ManagerAssignments").doc(manager.uid).set({ owner_id: owner.uid, firebase_uid: manager.uid, user_id: `business-${manager.uid}`, property_ids: [propertyId], properties: [{ property_id: propertyId, owner_id: owner.uid }], permissions: ["rooms", "utilityReadings", "maintenance"], status: "ACTIVE", account_status: "ACTIVE" });
  await db.collection("ManagerAssignments").doc(manager.uid).collection("properties").doc(propertyId).set({ property_id: propertyId, owner_id: owner.uid });
  paths.push(`ManagerAssignments/${manager.uid}`, `ManagerAssignments/${manager.uid}/properties/${propertyId}`);
  await db.collection("Tenants").doc(`tenant-${tenant.uid}`).set({ tenant_id: `tenant-${tenant.uid}`, owner_id: owner.uid, user_id: tenant.userId, link_status: "LINKED" });
  paths.push(`Tenants/tenant-${tenant.uid}`);
  server = app.listen(0, "127.0.0.1"); await new Promise((resolve) => server.once("listening", resolve)); baseUrl = `http://127.0.0.1:${server.address().port}`;
});
after(async () => {
  if (server) await new Promise((resolve) => server.close(resolve));
  for (const path of paths.reverse()) await db.doc(path).delete().catch(() => {});
  for (const uid of users) await auth.deleteUser(uid).catch(() => {});
});

test("Owner can hard-delete an unused room and its empty technical lock", async () => {
  const roomId = `room-empty-${owner.uid}`;
  await db.collection("Rooms").doc(roomId).set({ property_id: propertyId, room_status: "AVAILABLE" });
  await db.collection("ContractRoomLocks").doc(roomId).set({ owner_id: owner.uid, property_id: propertyId, room_id: roomId, contract_id: null });
  paths.push(`Rooms/${roomId}`, `ContractRoomLocks/${roomId}`);
  const result = await call(`/api/lifecycle/rooms/${roomId}`, owner);
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal(result.body.data.action, "DELETED");
  paths.push(`DataLifecycleAudits/${result.body.data.auditId}`);
  const audit = await db.doc(`DataLifecycleAudits/${result.body.data.auditId}`).get();
  assert.equal(audit.get("event_type"), "ROOM_DELETED");
  assert.equal(audit.get("target_id"), roomId);
  assert.equal(audit.get("actor_uid"), owner.uid);
  assert.equal((await db.doc(`Rooms/${roomId}`).get()).exists, false);
  assert.equal((await db.doc(`ContractRoomLocks/${roomId}`).get()).exists, false);
});

test("concurrent Owner room removals are idempotent and create only one deletion audit", async () => {
  const roomId = `room-race-${owner.uid}`;
  await db.collection("Rooms").doc(roomId).set({ property_id: propertyId, room_status: "AVAILABLE" });
  paths.push(`Rooms/${roomId}`);
  const results = await Promise.all([
    call(`/api/lifecycle/rooms/${roomId}`, owner),
    call(`/api/lifecycle/rooms/${roomId}`, owner),
  ]);
  assert.ok(results.every((result) => result.status === 200), JSON.stringify(results.map((result) => result.body)));
  assert.equal(results.filter((result) => result.body.data.action === "DELETED").length, 1);
  assert.equal(results.filter((result) => result.body.data.action === "NOT_FOUND").length, 1);
  const audits = await db.collection("DataLifecycleAudits").where("target_id", "==", roomId).get();
  assert.equal(audits.docs.filter((doc) => doc.get("event_type") === "ROOM_DELETED").length, 1);
  paths.push(...audits.docs.map((doc) => doc.ref.path));
  assert.equal((await db.doc(`Rooms/${roomId}`).get()).exists, false);
});

test("room history is archived, and a Manager cannot invoke lifecycle operations", async () => {
  const roomId = `room-history-${owner.uid}`;
  await db.collection("Rooms").doc(roomId).set({ property_id: propertyId, room_status: "AVAILABLE" });
  await db.collection("Contracts").doc(`ended-${roomId}`).set({ owner_id: owner.uid, property_id: propertyId, room_id: roomId, contract_status: "ENDED" });
  paths.push(`Rooms/${roomId}`, `Contracts/ended-${roomId}`);
  const result = await call(`/api/lifecycle/rooms/${roomId}`, owner);
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal(result.body.data.action, "ARCHIVED");
  paths.push(`DataLifecycleAudits/${result.body.data.auditId}`);
  assert.ok((await db.doc(`Rooms/${roomId}`).get()).get("archived_at"));
  assert.equal((await call(`/api/lifecycle/rooms/${roomId}`, manager)).status, 403);
  assert.equal((await db.doc(`Contracts/ended-${roomId}`).get()).exists, true);
});

test("property with rooms is archived without cascading deletion; an empty property is deleted", async () => {
  const propertyWithRooms = `property-with-rooms-${owner.uid}`;
  await db.collection("Properties").doc(propertyWithRooms).set({ owner_id: owner.uid, property_status: "ACTIVE" });
  paths.push(`Properties/${propertyWithRooms}`);
  const roomId = `room-property-${owner.uid}`;
  await db.collection("Rooms").doc(roomId).set({ property_id: propertyWithRooms, room_status: "AVAILABLE" }); paths.push(`Rooms/${roomId}`);
  const archived = await call(`/api/lifecycle/properties/${propertyWithRooms}`, owner);
  assert.equal(archived.status, 200, JSON.stringify(archived.body));
  assert.equal(archived.body.data.action, "ARCHIVED");
  paths.push(`DataLifecycleAudits/${archived.body.data.auditId}`);
  assert.equal((await db.doc(`Rooms/${roomId}`).get()).exists, true);
  const emptyId = `property-empty-${owner.uid}`;
  await db.collection("Properties").doc(emptyId).set({ owner_id: owner.uid, property_status: "ACTIVE" }); paths.push(`Properties/${emptyId}`);
  const deleted = await call(`/api/lifecycle/properties/${emptyId}`, owner);
  assert.equal(deleted.status, 200, JSON.stringify(deleted.body));
  assert.equal(deleted.body.data.action, "DELETED");
  paths.push(`DataLifecycleAudits/${deleted.body.data.auditId}`);
  assert.equal((await db.doc(`Properties/${emptyId}`).get()).exists, false);

  const paymentHistoryProperty = `property-with-orphan-payment-${owner.uid}`;
  await db.collection("Properties").doc(paymentHistoryProperty).set({ owner_id: owner.uid, property_status: "ACTIVE" });
  await db.collection("PaymentTransactions").doc(`payment-${paymentHistoryProperty}`).set({
    owner_id: owner.uid, property_id: paymentHistoryProperty, amount: 100,
  });
  paths.push(`Properties/${paymentHistoryProperty}`, `PaymentTransactions/payment-${paymentHistoryProperty}`);
  const preserved = await call(`/api/lifecycle/properties/${paymentHistoryProperty}`, owner);
  assert.equal(preserved.status, 200, JSON.stringify(preserved.body));
  assert.equal(preserved.body.data.action, "ARCHIVED");
  paths.push(`DataLifecycleAudits/${preserved.body.data.auditId}`);
  assert.equal((await db.doc(`Properties/${paymentHistoryProperty}`).get()).get("property_status"), "INACTIVE");
});

test("property lifecycle blocks active contracts and cross-owner access", async () => {
  const activeProperty = `property-active-${owner.uid}`;
  await db.collection("Properties").doc(activeProperty).set({ owner_id: owner.uid, property_status: "ACTIVE" }); paths.push(`Properties/${activeProperty}`);
  await db.collection("Contracts").doc(`contract-active-${activeProperty}`).set({ owner_id: owner.uid, property_id: activeProperty, room_id: "x", contract_status: "ACTIVE" }); paths.push(`Contracts/contract-active-${activeProperty}`);
  const result = await call(`/api/lifecycle/properties/${activeProperty}`, owner);
  assert.equal(result.status, 409); assert.equal(result.body.error.code, "PROPERTY_HAS_ACTIVE_CONTRACT");
  assert.equal((await call(`/api/lifecycle/properties/${propertyId}`, manager)).status, 403);
  const occupiedProperty = `property-occupied-without-contract-${owner.uid}`;
  await db.collection("Properties").doc(occupiedProperty).set({ owner_id: owner.uid, property_status: "ACTIVE" });
  await db.collection("Rooms").doc(`room-${occupiedProperty}`).set({ property_id: occupiedProperty, room_status: "OCCUPIED" });
  paths.push(`Properties/${occupiedProperty}`, `Rooms/room-${occupiedProperty}`);
  const occupied = await call(`/api/lifecycle/properties/${occupiedProperty}`, owner);
  assert.equal(occupied.status, 409);
  assert.equal(occupied.body.error.code, "PROPERTY_HAS_OCCUPIED_ROOM");

  const invitationProperty = `property-pending-invitation-${owner.uid}`;
  const invitationId = `pending-invitation-${owner.uid}`;
  await db.collection("Properties").doc(invitationProperty).set({ owner_id: owner.uid, property_status: "ACTIVE" });
  await db.collection("ManagerInvitations").doc(invitationId).set({ owner_id: owner.uid, status: "PENDING" });
  await db.collection("ManagerInvitations").doc(invitationId).collection("properties").doc(invitationProperty).set({
    owner_id: owner.uid, property_id: invitationProperty,
  });
  paths.push(`Properties/${invitationProperty}`, `ManagerInvitations/${invitationId}`, `ManagerInvitations/${invitationId}/properties/${invitationProperty}`);
  const pendingInviteBlock = await call(`/api/lifecycle/properties/${invitationProperty}`, owner);
  assert.equal(pendingInviteBlock.status, 409, JSON.stringify(pendingInviteBlock.body));
  assert.equal(pendingInviteBlock.body.error.code, "PROPERTY_MANAGER_ASSIGNED");
});

test("open maintenance blocks removal, while revoked assignments remain historical dependencies", async () => {
  const propertyWithRepair = `property-open-repair-${owner.uid}`;
  const roomWithRepair = `room-open-repair-${owner.uid}`;
  await db.collection("Properties").doc(propertyWithRepair).set({ owner_id: owner.uid, property_status: "ACTIVE" });
  await db.collection("Rooms").doc(roomWithRepair).set({ property_id: propertyWithRepair, room_status: "AVAILABLE" });
  await db.collection("MaintenanceRequests").doc(`repair-${roomWithRepair}`).set({
    property_id: propertyWithRepair, room_id: roomWithRepair, request_status: "PROCESSING",
  });
  paths.push(`Properties/${propertyWithRepair}`, `Rooms/${roomWithRepair}`, `MaintenanceRequests/repair-${roomWithRepair}`);
  assert.equal((await call(`/api/lifecycle/rooms/${roomWithRepair}`, owner)).body.error.code, "ROOM_HAS_OPEN_MAINTENANCE");
  assert.equal((await call(`/api/lifecycle/properties/${propertyWithRepair}`, owner)).body.error.code, "PROPERTY_HAS_OPEN_MAINTENANCE");

  const revokedProperty = `property-revoked-manager-${owner.uid}`;
  await db.collection("Properties").doc(revokedProperty).set({ owner_id: owner.uid, property_status: "ACTIVE" });
  const assignmentRef = db.collection("ManagerAssignments").doc(`revoked-${manager.uid}`);
  await assignmentRef.set({ owner_id: owner.uid, property_ids: [revokedProperty], status: "REVOKED", account_status: "DISABLED" });
  paths.push(`Properties/${revokedProperty}`, assignmentRef.path);
  const result = await call(`/api/lifecycle/properties/${revokedProperty}`, owner);
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal(result.body.data.action, "ARCHIVED");
  paths.push(`DataLifecycleAudits/${result.body.data.auditId}`);
  assert.equal((await db.doc(`Properties/${revokedProperty}`).get()).get("property_status"), "INACTIVE");
  assert.equal((await assignmentRef.get()).get("status"), "REVOKED");
});

test("Owner deletes an unused Tenant profile, archives history and blocks active obligations", async () => {
  const hash = createHash("sha256").update("0900000000").digest("hex");
  const unusedId = `tenant-unused-${owner.uid}`;
  await db.collection("Tenants").doc(unusedId).set({
    tenant_id: unusedId, owner_id: owner.uid, user_id: null,
    phone_number: "0900000000", phone_index_hash: hash,
  });
  await db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash}`).set({ tenant_id: unusedId });
  paths.push(`Tenants/${unusedId}`, `OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash}`);
  const deleted = await call(`/api/lifecycle/tenants/${unusedId}`, owner);
  assert.equal(deleted.status, 200, JSON.stringify(deleted.body));
  assert.equal(deleted.body.data.action, "DELETED");
  paths.push(`DataLifecycleAudits/${deleted.body.data.auditId}`);
  assert.equal((await db.doc(`Tenants/${unusedId}`).get()).exists, false);
  assert.equal((await db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash}`).get()).exists, false);
  assert.equal((await db.doc(`DataLifecycleAudits/${deleted.body.data.auditId}`).get()).get("event_type"), "TENANT_PROFILE_DELETED");

  const historyId = `tenant-history-${owner.uid}`;
  const oldContractId = `ended-${historyId}`;
  const oldInvoiceId = `paid-${historyId}`;
  await db.collection("Tenants").doc(historyId).set({ tenant_id: historyId, owner_id: owner.uid, user_id: null });
  await db.collection("Contracts").doc(oldContractId).set({ tenant_id: historyId, contract_status: "ENDED" });
  await db.collection("Invoices").doc(oldInvoiceId).set({ tenant_id: historyId, remaining_amount: 0, invoice_status: "PAID" });
  paths.push(`Tenants/${historyId}`, `Contracts/${oldContractId}`, `Invoices/${oldInvoiceId}`);
  const archived = await call(`/api/lifecycle/tenants/${historyId}`, owner);
  assert.equal(archived.status, 200, JSON.stringify(archived.body));
  assert.equal(archived.body.data.action, "ARCHIVED");
  paths.push(`DataLifecycleAudits/${archived.body.data.auditId}`);
  assert.equal((await db.doc(`Tenants/${historyId}`).get()).get("profile_status"), "ARCHIVED");
  assert.equal((await db.doc(`Contracts/${oldContractId}`).get()).exists, true);
  assert.equal((await db.doc(`Invoices/${oldInvoiceId}`).get()).exists, true);

  // Legacy profiles may predate phone_index_hash. The cleanup lookup remains
  // constrained to this Owner's phone-index subcollection and removes only
  // the matching index without requiring a collection-group index.
  const legacyIndexTenantId = `tenant-legacy-index-${owner.uid}`;
  const legacyIndexHash = createHash("sha256").update("0911111111").digest("hex");
  const legacyIndexRef = db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${legacyIndexHash}`);
  await db.collection("Tenants").doc(legacyIndexTenantId).set({
    tenant_id: legacyIndexTenantId, owner_id: owner.uid, user_id: null,
  });
  await legacyIndexRef.set({ tenant_id: legacyIndexTenantId });
  paths.push(`Tenants/${legacyIndexTenantId}`, legacyIndexRef.path);
  const legacyIndexDeleted = await call(`/api/lifecycle/tenants/${legacyIndexTenantId}`, owner);
  assert.equal(legacyIndexDeleted.status, 200, JSON.stringify(legacyIndexDeleted.body));
  assert.equal(legacyIndexDeleted.body.data.action, "DELETED");
  paths.push(`DataLifecycleAudits/${legacyIndexDeleted.body.data.auditId}`);
  assert.equal((await db.doc(`Tenants/${legacyIndexTenantId}`).get()).exists, false);
  assert.equal((await legacyIndexRef.get()).exists, false);

  const linkedId = `tenant-linked-no-history-${owner.uid}`;
  await db.collection("Tenants").doc(linkedId).set({
    tenant_id: linkedId, owner_id: owner.uid, user_id: tenant.userId, link_status: "LINKED",
  });
  paths.push(`Tenants/${linkedId}`);
  const linked = await call(`/api/lifecycle/tenants/${linkedId}`, owner);
  assert.equal(linked.status, 200, JSON.stringify(linked.body));
  assert.equal(linked.body.data.action, "ARCHIVED");
  paths.push(`DataLifecycleAudits/${linked.body.data.auditId}`);
  assert.equal((await db.doc(`Tenants/${linkedId}`).get()).get("user_id"), tenant.userId);

  const invitedId = `tenant-invited-${owner.uid}`;
  await db.collection("Tenants").doc(invitedId).set({ tenant_id: invitedId, owner_id: owner.uid, user_id: null });
  await db.collection("TenantLinkInvitations").doc(`invite-${invitedId}`).set({
    invitation_id: `invite-${invitedId}`, tenant_id: invitedId, owner_id: owner.uid, status: "PENDING",
  });
  paths.push(`Tenants/${invitedId}`, `TenantLinkInvitations/invite-${invitedId}`);
  const invitationBlocked = await call(`/api/lifecycle/tenants/${invitedId}`, owner);
  assert.equal(invitationBlocked.status, 409);
  assert.equal(invitationBlocked.body.error.code, "TENANT_HAS_OPEN_INVITATION");

  const activeId = `tenant-active-${owner.uid}`;
  await db.collection("Tenants").doc(activeId).set({ tenant_id: activeId, owner_id: owner.uid, user_id: null });
  await db.collection("Contracts").doc(`active-${activeId}`).set({ tenant_id: activeId, contract_status: "ACTIVE" });
  paths.push(`Tenants/${activeId}`, `Contracts/active-${activeId}`);
  const blocked = await call(`/api/lifecycle/tenants/${activeId}`, owner);
  assert.equal(blocked.status, 409);
  assert.equal(blocked.body.error.code, "TENANT_HAS_ACTIVE_CONTRACT");
  assert.equal((await db.doc(`Tenants/${activeId}`).get()).get("profile_status"), undefined);

  const representativeId = `tenant-representative-only-${owner.uid}`;
  const representativeContractId = `legacy-representative-contract-${representativeId}`;
  await db.collection("Tenants").doc(representativeId).set({ tenant_id: representativeId, owner_id: owner.uid, user_id: null });
  await db.collection("Contracts").doc(representativeContractId).set({
    representative_tenant_id: representativeId, contract_status: "ENDED",
  });
  paths.push(`Tenants/${representativeId}`, `Contracts/${representativeContractId}`);
  const legacyArchived = await call(`/api/lifecycle/tenants/${representativeId}`, owner);
  assert.equal(legacyArchived.status, 200, JSON.stringify(legacyArchived.body));
  assert.equal(legacyArchived.body.data.action, "ARCHIVED");
  paths.push(`DataLifecycleAudits/${legacyArchived.body.data.auditId}`);
  assert.equal((await db.doc(`Tenants/${representativeId}`).get()).get("profile_status"), "ARCHIVED");
});

test("linked Tenant can cancel only a pending maintenance request with an audited idempotent retry", async () => {
  const requestId = `maintenance-pending-${tenant.uid}`;
  const tenantId = `tenant-${tenant.uid}`;
  await db.collection("Rooms").doc("room-maintenance").set({ property_id: propertyId, room_status: "AVAILABLE" });
  await db.collection("Contracts").doc(`contract-maintenance-${tenant.uid}`).set({ tenant_id: tenantId, property_id: propertyId, room_id: "room-maintenance", contract_status: "ENDED" });
  paths.push("Rooms/room-maintenance", `Contracts/contract-maintenance-${tenant.uid}`);
  await db.collection("MaintenanceRequests").doc(requestId).set({
    request_id: requestId, tenant_id: tenantId, property_id: propertyId,
    room_id: "room-maintenance", request_status: "PENDING",
  });
  paths.push(`MaintenanceRequests/${requestId}`);
  assert.equal((await call(`/api/lifecycle/maintenance/${requestId}/cancel`, manager, "POST")).status, 403);
  assert.equal((await call(`/api/lifecycle/maintenance/${requestId}/cancel`, owner, "POST")).status, 403);
  const result = await call(`/api/lifecycle/maintenance/${requestId}/cancel`, tenant, "POST");
  assert.equal(result.status, 200, JSON.stringify(result.body));
  assert.equal(result.body.data.action, "CANCELLED");
  paths.push(`DataLifecycleAudits/${result.body.data.auditId}`);
  const cancelled = await db.doc(`MaintenanceRequests/${requestId}`).get();
  assert.equal(cancelled.get("request_status"), "CANCELLED");
  assert.equal(cancelled.get("cancelled_by"), tenant.uid);
  assert.equal((await db.doc(`DataLifecycleAudits/${result.body.data.auditId}`).get()).get("event_type"), "MAINTENANCE_REQUEST_CANCELLED");
  assert.equal((await call(`/api/lifecycle/maintenance/${requestId}/cancel`, tenant, "POST")).body.data.idempotent, true);
  const processingId = `maintenance-processing-${tenant.uid}`;
  await db.collection("MaintenanceRequests").doc(processingId).set({ request_id: processingId, tenant_id: tenantId, property_id: propertyId, room_id: "room-maintenance", request_status: "PROCESSING" });
  paths.push(`MaintenanceRequests/${processingId}`);
  const denied = await call(`/api/lifecycle/maintenance/${processingId}/cancel`, tenant, "POST");
  assert.equal(denied.status, 409);
  assert.equal(denied.body.error.code, "MAINTENANCE_NOT_CANCELLABLE");
});

test("unused utility reading deletion repairs the meter lock and refuses billing or history references", async () => {
  const roomId = `utility-room-${owner.uid}`;
  const firstId = `${roomId}_202701_ELECTRICITY`;
  const secondId = `${roomId}_202702_ELECTRICITY`;
  await db.collection("Rooms").doc(roomId).set({ property_id: propertyId, room_status: "AVAILABLE" });
  await db.collection("UtilityReadings").doc(firstId).set({ reading_id: firstId, owner_id: owner.uid, property_id: propertyId, room_id: roomId, utility_type: "ELECTRICITY", billing_period: "01/2027", reading_status: "CONFIRMED", previous_reading: 20, current_reading: 30, previous_reading_id: null });
  await db.collection("UtilityReadingLocks").doc(`${roomId}_ELECTRICITY`).set({ owner_id: owner.uid, property_id: propertyId, room_id: roomId, utility_type: "ELECTRICITY", current_reading_id: firstId });
  paths.push(`Rooms/${roomId}`, `UtilityReadings/${firstId}`, `UtilityReadingLocks/${roomId}_ELECTRICITY`);
  const deleted = await call(`/api/lifecycle/properties/${propertyId}/utility-readings/${firstId}`, owner);
  assert.equal(deleted.status, 200, JSON.stringify(deleted.body));
  assert.equal(deleted.body.data.action, "DELETED"); paths.push(`DataLifecycleAudits/${deleted.body.data.auditId}`);
  assert.equal((await db.doc(`UtilityReadings/${firstId}`).get()).exists, false);
  assert.equal((await db.doc(`UtilityReadingLocks/${roomId}_ELECTRICITY`).get()).exists, false);

  await db.collection("UtilityReadings").doc(firstId).set({ reading_id: firstId, owner_id: owner.uid, property_id: propertyId, room_id: roomId, utility_type: "ELECTRICITY", billing_period: "01/2027", reading_status: "CONFIRMED", previous_reading: 20, current_reading: 30, previous_reading_id: null });
  await db.collection("UtilityReadings").doc(secondId).set({ reading_id: secondId, owner_id: owner.uid, property_id: propertyId, room_id: roomId, utility_type: "ELECTRICITY", billing_period: "02/2027", reading_status: "CONFIRMED", previous_reading: 30, current_reading: 40, previous_reading_id: firstId });
  await db.collection("UtilityReadingLocks").doc(`${roomId}_ELECTRICITY`).set({ owner_id: owner.uid, property_id: propertyId, room_id: roomId, utility_type: "ELECTRICITY", current_reading_id: secondId });
  paths.push(`UtilityReadings/${firstId}`, `UtilityReadings/${secondId}`);
  const chained = await call(`/api/lifecycle/properties/${propertyId}/utility-readings/${firstId}`, owner);
  assert.equal(chained.status, 409); assert.equal(chained.body.error.code, "UTILITY_READING_CHAINED");
  assert.equal((await db.doc(`UtilityReadings/${firstId}`).get()).exists, true);
  const managerDelete = await call(`/api/lifecycle/properties/${propertyId}/utility-readings/${secondId}`, manager);
  assert.equal(managerDelete.status, 200, JSON.stringify(managerDelete.body));
  assert.equal((await db.doc(`UtilityReadings/${secondId}`).get()).exists, false);
});

test("unused services are deleted while applied service history is retained and stopped", async () => {
  const unusedId = `service-unused-${owner.uid}`;
  const historicalId = `service-used-${owner.uid}`;
  await db.collection("Services").doc(unusedId).set({ service_id: unusedId, owner_id: owner.uid, service_status: "ACTIVE" });
  await db.collection("Services").doc(historicalId).set({ service_id: historicalId, owner_id: owner.uid, service_status: "ACTIVE" });
  await db.collection("AppliedServices").doc(`application-${historicalId}`).set({ applied_service_id: `application-${historicalId}`, service_id: historicalId, owner_id: owner.uid, room_id: "room-service", effective_to: null });
  paths.push(`Services/${unusedId}`, `Services/${historicalId}`, `AppliedServices/application-${historicalId}`);
  const deleted = await call(`/api/lifecycle/services/${unusedId}`, owner);
  assert.equal(deleted.status, 200, JSON.stringify(deleted.body)); assert.equal(deleted.body.data.action, "DELETED");
  paths.push(`DataLifecycleAudits/${deleted.body.data.auditId}`);
  assert.equal((await db.doc(`Services/${unusedId}`).get()).exists, false);
  assert.equal((await call(`/api/lifecycle/services/${historicalId}`, manager)).status, 403);
  const archived = await call(`/api/lifecycle/services/${historicalId}`, owner);
  assert.equal(archived.status, 200, JSON.stringify(archived.body)); assert.equal(archived.body.data.action, "ARCHIVED");
  paths.push(`DataLifecycleAudits/${archived.body.data.auditId}`);
  assert.equal((await db.doc(`Services/${historicalId}`).get()).get("service_status"), "PAUSED");
  assert.ok((await db.doc(`AppliedServices/application-${historicalId}`).get()).get("effective_to"));

  const embeddedId = `service-invoice-snapshot-${owner.uid}`;
  const invoiceId = `invoice-line-item-${owner.uid}`;
  await db.collection("Services").doc(embeddedId).set({ service_id: embeddedId, owner_id: owner.uid, service_status: "ACTIVE" });
  await db.collection("Invoices").doc(invoiceId).set({
    invoice_id: invoiceId, owner_id: owner.uid,
    line_items: [{ service_id: embeddedId, amount: 100 }],
  });
  paths.push(`Services/${embeddedId}`, `Invoices/${invoiceId}`);
  const embeddedArchive = await call(`/api/lifecycle/services/${embeddedId}`, owner);
  assert.equal(embeddedArchive.status, 200, JSON.stringify(embeddedArchive.body));
  assert.equal(embeddedArchive.body.data.action, "ARCHIVED");
  paths.push(`DataLifecycleAudits/${embeddedArchive.body.data.auditId}`);
  assert.equal((await db.doc(`Services/${embeddedId}`).get()).get("service_status"), "PAUSED");
});

test("unused current utility rates can be removed and rates referenced by bills are ended, not erased", async () => {
  const unusedId = `rate-unused-${owner.uid}`;
  await db.collection("UtilityRates").doc(unusedId).set({ rate_id: unusedId, owner_id: owner.uid, property_id: propertyId, utility_type: "WATER", unit_price: 12000, effective_to: null });
  await db.collection("Properties").doc(propertyId).collection("UtilityRateLocks").doc("WATER").set({ owner_id: owner.uid, property_id: propertyId, utility_type: "WATER", current_rate_id: unusedId, previous_rate_id: null });
  paths.push(`UtilityRates/${unusedId}`, `Properties/${propertyId}/UtilityRateLocks/WATER`);
  const removed = await call(`/api/lifecycle/properties/${propertyId}/utility-rates/${unusedId}`, owner);
  assert.equal(removed.status, 200, JSON.stringify(removed.body)); assert.equal(removed.body.data.action, "DELETED");
  paths.push(`DataLifecycleAudits/${removed.body.data.auditId}`);
  assert.equal((await db.doc(`UtilityRates/${unusedId}`).get()).exists, false);

  const usedId = `rate-used-${owner.uid}`;
  await db.collection("UtilityRates").doc(usedId).set({ rate_id: usedId, owner_id: owner.uid, property_id: propertyId, utility_type: "ELECTRICITY", unit_price: 3800, effective_to: null });
  await db.collection("InvoiceDetails").doc(`detail-${usedId}`).set({ owner_id: owner.uid, property_id: propertyId, utility_rate_id: usedId });
  await db.collection("Properties").doc(propertyId).collection("UtilityRateLocks").doc("ELECTRICITY").set({ owner_id: owner.uid, property_id: propertyId, utility_type: "ELECTRICITY", current_rate_id: usedId });
  paths.push(`UtilityRates/${usedId}`, `InvoiceDetails/detail-${usedId}`, `Properties/${propertyId}/UtilityRateLocks/ELECTRICITY`);
  const archived = await call(`/api/lifecycle/properties/${propertyId}/utility-rates/${usedId}`, owner);
  assert.equal(archived.status, 200, JSON.stringify(archived.body)); assert.equal(archived.body.data.action, "ARCHIVED");
  paths.push(`DataLifecycleAudits/${archived.body.data.auditId}`);
  assert.equal((await db.doc(`UtilityRates/${usedId}`).get()).exists, true);
  assert.ok((await db.doc(`UtilityRates/${usedId}`).get()).get("effective_to"));
  assert.equal((await db.doc(`Properties/${propertyId}/UtilityRateLocks/ELECTRICITY`).get()).get("current_rate_id"), null);
});

test("notification dismissal deletes only personal notices and hides scoped Manager events", async () => {
  const ownerNoticeId = `notice-owner-${owner.uid}`;
  await db.collection("Notifications").doc(ownerNoticeId).set({ notification_id: ownerNoticeId, recipient_user_id: owner.uid, owner_id: owner.uid, notification_type: "MAINTENANCE_STATUS_UPDATED" });
  paths.push(`Notifications/${ownerNoticeId}`);
  const ownerDeleted = await call(`/api/lifecycle/notifications/${ownerNoticeId}`, owner);
  assert.equal(ownerDeleted.status, 200, JSON.stringify(ownerDeleted.body)); assert.equal(ownerDeleted.body.data.action, "DELETED");
  paths.push(`DataLifecycleAudits/${ownerDeleted.body.data.auditId}`);
  assert.equal((await db.doc(`Notifications/${ownerNoticeId}`).get()).exists, false);

  const tenantNoticeId = `notice-tenant-${tenant.uid}`;
  await db.collection("Notifications").doc(tenantNoticeId).set({
    notification_id: tenantNoticeId, recipient_user_id: tenant.userId,
    recipient_role: "TENANT", notification_type: "INVOICE_ISSUED",
  });
  paths.push(`Notifications/${tenantNoticeId}`);
  const tenantDeleted = await call(`/api/lifecycle/notifications/${tenantNoticeId}`, tenant);
  assert.equal(tenantDeleted.status, 200, JSON.stringify(tenantDeleted.body));
  assert.equal(tenantDeleted.body.data.action, "DELETED");
  paths.push(`DataLifecycleAudits/${tenantDeleted.body.data.auditId}`);

  const foreignNoticeId = `notice-foreign-tenant-${tenant.uid}`;
  await db.collection("Notifications").doc(foreignNoticeId).set({
    notification_id: foreignNoticeId, recipient_user_id: `other-${tenant.userId}`,
    recipient_role: "TENANT", notification_type: "INVOICE_ISSUED",
  });
  paths.push(`Notifications/${foreignNoticeId}`);
  assert.equal((await call(`/api/lifecycle/notifications/${foreignNoticeId}`, tenant)).status, 404);
  assert.equal((await db.doc(`Notifications/${foreignNoticeId}`).get()).exists, true);

  const requestId = `notice-repair-${owner.uid}`;
  const managerNoticeId = `${requestId}_MANAGER_MAINTENANCE_REQUEST_CREATED`;
  await db.collection("MaintenanceRequests").doc(requestId).set({ request_id: requestId, owner_id: owner.uid, property_id: propertyId, room_id: "room-notice", request_status: "PENDING" });
  paths.push(`MaintenanceRequests/${requestId}`);
  const managerHidden = await call(`/api/lifecycle/notifications/${managerNoticeId}`, manager);
  assert.equal(managerHidden.status, 200, JSON.stringify(managerHidden.body)); assert.equal(managerHidden.body.data.action, "HIDDEN");
  const marker = await db.doc(`ManagerNotificationReads/${manager.uid}/items/${managerNoticeId}`).get();
  assert.equal(marker.get("is_read"), true); assert.equal(marker.get("source_status"), "HIDDEN:REQUEST_CREATED");
  paths.push(`ManagerNotificationReads/${manager.uid}/items/${managerNoticeId}`, `DataLifecycleAudits/${managerHidden.body.data.auditId}`);
  assert.equal((await call(`/api/lifecycle/notifications/${managerNoticeId}`, tenant)).status, 404);
});
