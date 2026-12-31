'use strict';

const assert = require('node:assert/strict');
const { after, before, test } = require('node:test');
const { createRequire } = require('node:module');
const path = require('node:path');

if (process.env.GCLOUD_PROJECT !== 'demo-rentflow' ||
    !process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  throw new Error('Lifecycle Tenant Rules test requires demo-rentflow Auth and Firestore emulators.');
}

const requireFunctions = createRequire(path.resolve('functions/package.json'));
const { initializeApp, deleteApp } = requireFunctions('firebase-admin/app');
const { getAuth } = requireFunctions('firebase-admin/auth');
const { getFirestore } = requireFunctions('firebase-admin/firestore');
const app = initializeApp({ projectId: 'demo-rentflow' }, 'lifecycle-tenant-rules');
const auth = getAuth(app);
const db = getFirestore(app);
let tenant;

async function signIn(email, password) {
  const response = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  return (await response.json()).idToken;
}

before(async () => {
  const email = `lifecycle-tenant-${Date.now()}@example.invalid`;
  const password = 'Rules-test-only-42!';
  const user = await auth.createUser({ email, password, emailVerified: true });
  tenant = { uid: user.uid, email };
  await db.doc(`Users/${user.uid}`).set({
    user_id: user.uid, firebase_uid: user.uid, email, role: 'TENANT', account_status: 'ACTIVE',
  });
  await db.doc(`AuthUidMappings/${user.uid}`).set({ user_document_id: user.uid, user_id: user.uid });
  await db.doc('MaintenanceRequests/lifecycle-pending').set({
    request_id: 'lifecycle-pending', tenant_id: 'tenant-profile', property_id: 'property',
    room_id: 'room', request_status: 'PENDING', manager_id: '', resolution_note: '',
    updated_at: new Date(), completed_at: null,
  });
  tenant.token = await signIn(email, password);
});

after(async () => {
  await db.doc('MaintenanceRequests/lifecycle-pending').delete().catch(() => {});
  if (tenant) {
    await db.doc(`AuthUidMappings/${tenant.uid}`).delete().catch(() => {});
    await db.doc(`Users/${tenant.uid}`).delete().catch(() => {});
    await auth.deleteUser(tenant.uid).catch(() => {});
  }
  await deleteApp(app);
});

test('Tenant cannot cancel or delete a request directly through Firestore Client SDK', async () => {
  const root = `projects/demo-rentflow/databases/(default)/documents`;
  const response = await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}:commit`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${tenant.token}` },
    body: JSON.stringify({ writes: [{
      update: { name: `${root}/MaintenanceRequests/lifecycle-pending`, fields: {
        request_status: { stringValue: 'CANCELLED' },
      } },
      updateMask: { fieldPaths: ['request_status'] },
      currentDocument: { exists: true },
    }] }),
  });
  assert.equal(response.status, 403, await response.text());
  const deleteResponse = await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}:commit`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${tenant.token}` },
    body: JSON.stringify({ writes: [{ delete: `${root}/MaintenanceRequests/lifecycle-pending` }] }),
  });
  assert.equal(deleteResponse.status, 403, await deleteResponse.text());
});
