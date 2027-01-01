const assert = require("node:assert/strict");
const { after, before, test } = require("node:test");

const projectId = process.env.FIREBASE_PROJECT_ID;
const authEmulatorHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (
  projectId !== "demo-rentflow" ||
  !authEmulatorHost ||
  !process.env.FIRESTORE_EMULATOR_HOST
) {
  throw new Error(
    "Authorization tests require the demo-rentflow Auth and Firestore emulators.",
  );
}

const { auth, db } = require("../src/config/firebase");
const app = require("../src/app");
const { authenticate } = require("../src/middlewares/auth.middleware");

const password = "Emulator-test-RentFlow-42!";
const uidByKey = new Map();
const pathsToDelete = [];
let server;
let baseUrl;
let ownerToken;
let managerToken;
let managerWithoutBillsToken;
let tenantToken;
let lockedToken;
let unmappedToken;
let assignedPropertyId;
let outsidePropertyId;

async function createEmulatorUser(key) {
  const email = `${key}-${Date.now()}-${Math.random().toString(16).slice(2)}@example.invalid`;
  const response = await fetch(
    `http://${authEmulatorHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
    {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  const body = await response.json();
  assert.equal(response.status, 200, JSON.stringify(body));
  uidByKey.set(key, body.localId);
  return { uid: body.localId, token: body.idToken, email };
}

function userDocument({ uid, userId, name, role, status = "ACTIVE" }) {
  return {
    user_id: userId,
    firebase_uid: uid,
    full_name: name,
    email: `${name.toLowerCase().replaceAll(" ", ".")}@example.invalid`,
    phone_number: "",
    role,
    account_status: status,
    created_at: new Date(),
    updated_at: new Date(),
  };
}

async function seedIdentity({ uid, userDocumentId, userId, name, role, status }) {
  await db.collection("AuthUidMappings").doc(uid).set({
    user_document_id: userDocumentId,
    user_id: userId,
    created_at: new Date(),
  });
  await db.collection("Users").doc(userDocumentId).set(
    userDocument({ uid, userId, name, role, status }),
  );
  pathsToDelete.push(`AuthUidMappings/${uid}`, `Users/${userDocumentId}`);
}

async function request(path, token, { method = "GET", body } = {}) {
  const headers = {};
  if (token) headers.authorization = `Bearer ${token}`;
  if (body !== undefined) headers["content-type"] = "application/json";
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  return { status: response.status, body: await response.json() };
}

before(async () => {
  const owner = await createEmulatorUser("authorization-owner");
  const manager = await createEmulatorUser("authorization-manager");
  const limitedManager = await createEmulatorUser("authorization-manager-limited");
  const tenant = await createEmulatorUser("authorization-tenant");
  const locked = await createEmulatorUser("authorization-locked");
  const unmapped = await createEmulatorUser("authorization-unmapped");

  ownerToken = owner.token;
  managerToken = manager.token;
  managerWithoutBillsToken = limitedManager.token;
  tenantToken = tenant.token;
  lockedToken = locked.token;
  unmappedToken = unmapped.token;

  // Deliberately use Users document IDs and business user IDs different from
  // Firebase UIDs to catch identity conflation.
  const ownerUserDocumentId = "authz-owner-user-document";
  const ownerBusinessUserId = "authz-owner-business-user";
  const managerUserDocumentId = "authz-manager-user-document";
  const managerBusinessUserId = "authz-manager-business-user";
  const limitedManagerUserDocumentId = "authz-limited-manager-user-document";
  const limitedManagerBusinessUserId = "authz-limited-manager-business-user";
  const tenantUserDocumentId = "authz-tenant-user-document";
  const tenantBusinessUserId = "authz-tenant-business-user";
  const lockedUserDocumentId = "authz-locked-user-document";
  const lockedBusinessUserId = "authz-locked-business-user";

  await seedIdentity({
    uid: owner.uid,
    userDocumentId: ownerUserDocumentId,
    userId: ownerBusinessUserId,
    name: "Authz Owner",
    role: "OWNER",
  });
  await seedIdentity({
    uid: manager.uid,
    userDocumentId: managerUserDocumentId,
    userId: managerBusinessUserId,
    name: "Authz Manager",
    role: "MANAGER",
  });
  await seedIdentity({
    uid: limitedManager.uid,
    userDocumentId: limitedManagerUserDocumentId,
    userId: limitedManagerBusinessUserId,
    name: "Authz Limited Manager",
    role: "MANAGER",
  });
  await seedIdentity({
    uid: tenant.uid,
    userDocumentId: tenantUserDocumentId,
    userId: tenantBusinessUserId,
    name: "Authz Tenant",
    role: "TENANT",
  });
  await seedIdentity({
    uid: locked.uid,
    userDocumentId: lockedUserDocumentId,
    userId: lockedBusinessUserId,
    name: "Authz Locked User",
    role: "OWNER",
    status: "SUSPENDED",
  });

  assignedPropertyId = `authz-assigned-${owner.uid}`;
  outsidePropertyId = `authz-outside-${owner.uid}`;
  const foreignOwnerId = `authz-foreign-owner-${owner.uid}`;

  await db.collection("Properties").doc(assignedPropertyId).set({
    owner_id: owner.uid,
    property_name: "Assigned Demo Property",
  });
  await db.collection("Properties").doc(outsidePropertyId).set({
    owner_id: foreignOwnerId,
    property_name: "Outside Demo Property",
  });
  pathsToDelete.push(
    `Properties/${assignedPropertyId}`,
    `Properties/${outsidePropertyId}`,
  );

  for (const [managerUser, permissions] of [
    [manager, ["bills", "services"]],
    [limitedManager, ["maintenance"]],
  ]) {
    const assignmentRef = db.collection("ManagerAssignments").doc(managerUser.uid);
    await assignmentRef.set({
      owner_id: owner.uid,
      firebase_uid: managerUser.uid,
      user_id: managerUser === manager ? managerBusinessUserId : limitedManagerBusinessUserId,
      email: managerUser.email,
      full_name: "Authz Manager",
      property_ids: [assignedPropertyId],
      permissions,
      status: "ACTIVE",
      account_status: "ACTIVE",
    });
    await assignmentRef.collection("properties").doc(assignedPropertyId).set({
      owner_id: owner.uid,
      property_id: assignedPropertyId,
    });
    pathsToDelete.push(
      `ManagerAssignments/${managerUser.uid}`,
      `ManagerAssignments/${managerUser.uid}/properties/${assignedPropertyId}`,
    );
  }

  const tenantProfiles = [
    { id: `authz-tenant-a-${tenant.uid}`, ownerId: owner.uid },
    { id: `authz-tenant-b-${tenant.uid}`, ownerId: foreignOwnerId },
  ];
  for (const profile of tenantProfiles) {
    await db.collection("Tenants").doc(profile.id).set({
      tenant_id: profile.id,
      owner_id: profile.ownerId,
      user_id: tenantUserDocumentId,
      link_status: "LINKED",
      full_name: "Authz Tenant",
    });
    pathsToDelete.push(`Tenants/${profile.id}`);
  }

  app.post(
    "/__test/properties/:propertyId/bills",
    authenticate,
    app.locals.authorization.loadBusinessUser,
    app.locals.authorization.requirePermission("bills"),
    (req, res) =>
      res.json({
        success: true,
        data: {
          actorUid: req.businessUser.firebaseUid,
          ownerId: req.businessUser.ownerId,
          role: req.businessUser.role,
        },
      }),
  );

  server = app.listen(0, "127.0.0.1");
  await new Promise((resolve) => server.once("listening", resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  if (server) await new Promise((resolve) => server.close(resolve));
  for (const path of pathsToDelete.reverse()) {
    await db.doc(path).delete().catch(() => {});
  }
  for (const uid of uidByKey.values()) {
    await auth.deleteUser(uid).catch(() => {});
  }
});

test("requires a valid Firebase ID token", async () => {
  assert.equal((await request("/api/auth/me")).status, 401);
  const fake = await request("/api/auth/me", "not-a-firebase-token");
  assert.equal(fake.status, 401);
  assert.equal(fake.body.error.code, "AUTH_TOKEN_INVALID");
});

test("liveness and readiness are separate and disclose no Firestore data", async () => {
  const live = await request("/api/health/live");
  assert.equal(live.status, 200);
  assert.equal(live.body.status, "live");
  assert.equal(Object.hasOwn(live.body, "projectId"), false);

  const ready = await request("/api/health/ready");
  assert.equal(ready.status, 200);
  assert.equal(ready.body.status, "ready");
  assert.deepEqual(ready.body.dependencies, { firestore: "ready" });
  assert.equal(ready.body.environment, "development");
  assert.equal(ready.body.writesEnabled, true);
  assert.equal(Object.hasOwn(ready.body, "data"), false);
});

test("resolves Owner profile through AuthUidMappings without trusting request claims", async () => {
  const me = await request("/api/auth/me", ownerToken);
  assert.equal(me.status, 200);
  assert.equal(me.body.data.role, "OWNER");
  assert.equal(me.body.data.ownerId, uidByKey.get("authorization-owner"));
  assert.notEqual(me.body.data.userDocumentId, me.body.data.firebaseUid);
  assert.equal(Object.hasOwn(me.body.data, "phoneNumber"), false);

  const access = await request(
    `/__test/properties/${assignedPropertyId}/bills`,
    ownerToken,
    {
      method: "POST",
      body: { role: "TENANT", ownerId: "attacker-owner", userId: "attacker-user" },
    },
  );
  assert.equal(access.status, 200);
  assert.equal(access.body.data.role, "OWNER");
  assert.equal(access.body.data.ownerId, uidByKey.get("authorization-owner"));
});

test("resolves Manager owner, permission, and assigned-property scope from Firestore", async () => {
  const me = await request("/api/auth/me", managerToken);
  assert.equal(me.status, 200);
  assert.equal(me.body.data.role, "MANAGER");
  assert.equal(me.body.data.ownerId, uidByKey.get("authorization-owner"));
  assert.deepEqual(me.body.data.manager.propertyIds, [assignedPropertyId]);
  assert.deepEqual(me.body.data.manager.permissions, ["bills", "services"]);

  assert.equal(
    (await request(`/__test/properties/${assignedPropertyId}/bills`, managerToken, {
      method: "POST",
      body: { ownerId: "attacker-owner", role: "OWNER" },
    })).status,
    200,
  );
  assert.equal(
    (await request(`/__test/properties/${outsidePropertyId}/bills`, managerToken, {
      method: "POST",
    })).status,
    403,
  );
  assert.equal(
    (await request(`/__test/properties/${assignedPropertyId}/bills`, managerWithoutBillsToken, {
      method: "POST",
    })).status,
    403,
  );

  // Changes made by Owner are re-read on the next request; no permission is
  // cached in the incoming token or accepted from the request body.
  await db.collection("ManagerAssignments").doc(uidByKey.get("authorization-manager")).update({
    permissions: ["services"],
  });
  assert.equal(
    (await request(`/__test/properties/${assignedPropertyId}/bills`, managerToken, {
      method: "POST",
    })).status,
    403,
  );

  await db.collection("ManagerAssignments").doc(uidByKey.get("authorization-manager")).update({
    status: "SUSPENDED",
  });
  const suspendedAssignment = await request("/api/auth/me", managerToken);
  assert.equal(suspendedAssignment.status, 403);
  assert.equal(
    suspendedAssignment.body.error.code,
    "MANAGER_ASSIGNMENT_INACTIVE",
  );
});

test("resolves multiple linked Tenant business profiles without exposing profile fields", async () => {
  const me = await request("/api/auth/me", tenantToken);
  assert.equal(me.status, 200);
  assert.equal(me.body.data.role, "TENANT");
  assert.equal(me.body.data.tenantProfiles.length, 2);
  assert.deepEqual(new Set(me.body.data.ownerIds), new Set([
    uidByKey.get("authorization-owner"),
    `authz-foreign-owner-${uidByKey.get("authorization-owner")}`,
  ]));
  assert.equal(Object.hasOwn(me.body.data.tenantProfiles[0], "full_name"), false);
  assert.equal(
    (await request(`/__test/properties/${assignedPropertyId}/bills`, tenantToken, {
      method: "POST",
    })).status,
    403,
  );
});

test("rejects locked accounts and valid Firebase users without UID mappings", async () => {
  const locked = await request("/api/auth/me", lockedToken);
  assert.equal(locked.status, 403);
  assert.equal(locked.body.error.code, "ACCOUNT_INACTIVE");

  const unmapped = await request("/api/auth/me", unmappedToken);
  assert.equal(unmapped.status, 403);
  assert.equal(unmapped.body.error.code, "BUSINESS_PROFILE_NOT_FOUND");
});
