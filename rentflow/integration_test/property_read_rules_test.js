'use strict';

const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const functionsRequire = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = functionsRequire('firebase-admin/app');
const { getAuth } = functionsRequire('firebase-admin/auth');
const { getFirestore } = functionsRequire('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the demo-rentflow Firestore and Auth emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const firestore = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;

async function account(email, { role = 'OWNER', verified = true, profile = true } = {}) {
  const password = 'Test-only-password-42!';
  const user = await auth.createUser({ email, password, emailVerified: verified });
  if (profile) {
    await db.doc(`Users/${user.uid}`).set({
      user_id: user.uid, firebase_uid: user.uid, email: user.email,
      role, account_status: 'ACTIVE',
    });
    await db.doc(`AuthUidMappings/${user.uid}`).set({
      user_document_id: user.uid, user_id: user.uid,
    });
  }
  const response = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  assert.equal(response.status, 200);
  return { uid: user.uid, token: (await response.json()).idToken };
}

function headers(user) {
  return {
    'Content-Type': 'application/json',
    ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
  };
}

function read(user, path) {
  return fetch(`${firestore}/${path}`, { headers: headers(user) });
}

function query(user, uid) {
  return fetch(`${firestore}:runQuery`, {
    method: 'POST', headers: headers(user),
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'Properties' }],
        ...(uid == null ? {} : {
          where: { fieldFilter: {
            field: { fieldPath: 'owner_id' }, op: 'EQUAL', value: { stringValue: uid },
          } },
        }),
      },
    }),
  });
}

function queryRooms(user, propertyId) {
  return fetch(`${firestore}:runQuery`, {
    method: 'POST', headers: headers(user),
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'Rooms' }],
        ...(propertyId == null ? {} : {
          where: { fieldFilter: {
            field: { fieldPath: 'property_id' }, op: 'EQUAL',
            value: { stringValue: propertyId },
          } },
        }),
      },
    }),
  });
}

function commit(user, writes) {
  return fetch(`${firestore}:commit`, {
    method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
  });
}

after(async () => deleteApp(app));

test('only active verified owners can query their own properties, including an empty list', async () => {
  const owner = await account('read-owner@example.invalid');
  const other = await account('read-other@example.invalid');
  const tenant = await account('read-tenant@example.invalid', { role: 'TENANT' });
  const unverified = await account('read-unverified@example.invalid', { verified: false });
  const noProfile = await account('read-no-profile@example.invalid', { profile: false });

  const empty = await query(owner, owner.uid);
  assert.equal(empty.status, 200);
  assert.equal((await empty.json()).filter(row => row.document).length, 0);

  await db.doc('Properties/read-first').set({ owner_id: owner.uid });
  await db.doc('Properties/read-second').set({ owner_id: other.uid });
  await db.doc('Properties/read-invalid').set({ owner_id: 123 });
  const own = await query(owner, owner.uid);
  assert.equal(own.status, 200);
  const documents = (await own.json()).filter(row => row.document);
  assert.equal(documents.length, 1);
  assert.equal(documents[0].document.name, `${root}/Properties/read-first`);
  assert.equal((await read(owner, 'Properties/read-first')).status, 200);
  assert.equal((await read(owner, 'Properties/read-second')).status, 403);
  assert.equal((await read(owner, 'Properties/read-invalid')).status, 403);
  assert.equal((await read(other, 'Properties/read-second')).status, 200);
  assert.equal((await read(other, 'Properties/read-first')).status, 403);
  assert.equal((await query(owner, other.uid)).status, 403);
  assert.equal((await query(owner, null)).status, 403);
  assert.equal((await query(tenant, owner.uid)).status, 403);
  assert.equal((await read(tenant, 'Properties/read-first')).status, 403);
  assert.equal((await query(null, owner.uid)).status, 403);
  assert.equal((await read(null, 'Properties/read-first')).status, 403);
  assert.equal((await query(unverified, unverified.uid)).status, 403);
  assert.equal((await query(noProfile, noProfile.uid)).status, 403);

  await db.doc(`Users/${owner.uid}`).update({ account_status: 'DISABLED' });
  assert.equal((await query(owner, owner.uid)).status, 403);
  await db.doc(`Users/${owner.uid}`).update({ account_status: 'ACTIVE' });
  await db.doc(`Users/${owner.uid}`).update({ email: 'different@example.invalid' });
  assert.equal((await query(owner, owner.uid)).status, 403);
  await db.doc(`Users/${owner.uid}`).update({ email: 'read-owner@example.invalid', firebase_uid: other.uid });
  assert.equal((await query(owner, owner.uid)).status, 403);
  await db.doc(`Users/${owner.uid}`).update({ firebase_uid: owner.uid });
  await db.doc(`AuthUidMappings/${owner.uid}`).update({ user_id: 'incorrect' });
  assert.equal((await query(owner, owner.uid)).status, 403);
});

test('Property writes remain validated and Room reads stay Owner-scoped', async () => {
  const owner = await account('read-write-owner@example.invalid');
  const other = await account('read-write-other@example.invalid');
  const tenant = await account('read-write-tenant@example.invalid', { role: 'TENANT' });
  await db.doc('Properties/write-owned').set({ owner_id: owner.uid });
  await db.doc('Properties/write-other').set({ owner_id: other.uid });
  await db.doc('Rooms/read-owned').set({ property_id: 'write-owned' });
  await db.doc('Rooms/read-other').set({ property_id: 'write-other' });

  assert.equal((await read(owner, 'Properties/write-owned')).status, 200);
  assert.equal((await read(other, 'Properties/write-owned')).status, 403);
  assert.equal((await read(tenant, 'Properties/write-owned')).status, 403);
  assert.equal((await read(owner, 'Rooms/read-owned')).status, 200);
  assert.equal((await read(other, 'Rooms/read-owned')).status, 403);
  assert.equal((await read(tenant, 'Rooms/read-owned')).status, 403);
  assert.equal((await queryRooms(owner, 'write-owned')).status, 200);
  assert.equal((await queryRooms(owner, 'write-other')).status, 403);
  assert.equal((await queryRooms(owner, null)).status, 403);
});
