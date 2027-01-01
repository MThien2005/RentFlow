'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const requireFunctions = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = requireFunctions('firebase-admin/app');
const { getAuth } = requireFunctions('firebase-admin/auth');
const { getFirestore } = requireFunctions('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('PayOS Rules tests require the explicitly configured demo-rentflow Auth and Firestore emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' }, `payos-rules-${Date.now()}`);
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const users = [];
const paths = [];
let owner;
let tenant;

async function createAccount(role) {
  const email = `payos-rules-${role.toLowerCase()}-${Date.now()}-${Math.random().toString(16).slice(2)}@example.invalid`;
  const account = await auth.createUser({ email, password: 'Rules-test-PayOS-42!', emailVerified: true });
  users.push(account.uid);
  const userDocumentId = `payos-rules-user-${account.uid}`;
  await db.collection('Users').doc(userDocumentId).set({
    user_id: `business-${account.uid}`, firebase_uid: account.uid, email,
    role, account_status: 'ACTIVE', full_name: 'Rules Test',
  });
  await db.collection('AuthUidMappings').doc(account.uid).set({
    user_document_id: userDocumentId, user_id: `business-${account.uid}`,
  });
  paths.push(`Users/${userDocumentId}`, `AuthUidMappings/${account.uid}`);
  const response = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`, {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, password: 'Rules-test-PayOS-42!', returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  return { uid: account.uid, token: (await response.json()).idToken };
}

before(async () => {
  owner = await createAccount('OWNER');
  tenant = await createAccount('TENANT');
  await db.collection('OwnerPayOSChannels').doc(owner.uid).set({ owner_id: owner.uid,
    encrypted_credentials: { version: 1, ciphertext: 'synthetic-only' }, enabled: true });
  await db.collection('PayOSPaymentOrders').doc('payos-rules-order').set({ order_code: 321,
    owner_id: owner.uid, invoice_id: 'rules-invoice', tenant_user_id: tenant.uid, status: 'PENDING' });
  await db.collection('PayOSInvoiceLocks').doc('rules-invoice').set({ owner_id: owner.uid,
    invoice_id: 'rules-invoice', order_code: 321, status: 'PENDING' });
  paths.push('OwnerPayOSChannels/' + owner.uid, 'PayOSPaymentOrders/payos-rules-order', 'PayOSInvoiceLocks/rules-invoice');
});

after(async () => {
  for (const path of paths) {
    const [collection, id] = path.split('/');
    await db.collection(collection).doc(id).delete().catch(() => undefined);
  }
  for (const uid of users) await auth.deleteUser(uid).catch(() => undefined);
  await deleteApp(app);
});

function headers(account) { return { authorization: `Bearer ${account.token}`, 'content-type': 'application/json' }; }

test('Owner and Tenant Client SDK REST reads cannot access payOS channel, order, or lock collections', async () => {
  for (const account of [owner, tenant]) {
    for (const path of [`OwnerPayOSChannels/${owner.uid}`, 'PayOSPaymentOrders/payos-rules-order', 'PayOSInvoiceLocks/rules-invoice']) {
      const response = await fetch(`${url}/${path}`, { headers: headers(account) });
      assert.equal(response.status, 403, `${account.uid} unexpectedly read ${path}`);
    }
  }
});

test('Client SDK cannot create a payment order or mutate the stored encrypted Owner channel', async () => {
  const order = await fetch(`${url}/PayOSPaymentOrders?documentId=forged-order`, {
    method: 'POST', headers: headers(tenant),
    body: JSON.stringify({ fields: { order_code: { integerValue: '444' }, owner_id: { stringValue: owner.uid } } }),
  });
  assert.equal(order.status, 403);
  const channel = await fetch(`${url}/OwnerPayOSChannels/${owner.uid}?updateMask.fieldPaths=enabled`, {
    method: 'PATCH', headers: headers(owner),
    body: JSON.stringify({ fields: { enabled: { booleanValue: false } } }),
  });
  assert.equal(channel.status, 403);
});

