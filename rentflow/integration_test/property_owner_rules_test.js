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
const str = value => ({ stringValue: value });
const timestamp = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });
const document = path => `${root}/${path}`;

function headers(user) {
  return {
    'Content-Type': 'application/json',
    ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
  };
}

function commit(user, writes) {
  return fetch(`${firestore}:commit`, {
    method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
  });
}

function read(user, path) {
  return fetch(`${firestore}/${path}`, { headers: headers(user) });
}

function query(user, uid) {
  return fetch(`${firestore}:runQuery`, {
    method: 'POST', headers: headers(user),
    body: JSON.stringify({ structuredQuery: {
      from: [{ collectionId: 'Properties' }],
      where: { fieldFilter: {
        field: { fieldPath: 'owner_id' }, op: 'EQUAL', value: str(uid),
      } },
    } }),
  });
}

async function account(email, verified = true) {
  const password = 'Test-only-password-42!';
  const user = await auth.createUser({ email, password, emailVerified: verified });
  const response = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  assert.equal(response.status, 200);
  return { uid: user.uid, email, token: (await response.json()).idToken };
}

function create(path, fields, times) {
  return {
    update: { name: document(path), fields },
    currentDocument: { exists: false },
    updateTransforms: times.map(timestamp),
  };
}

async function register(user, role) {
  const phone = role === 'OWNER' ? '' : '0900000000';
  const writes = [
    create(`Users/${user.uid}`, {
      user_id: str(user.uid), firebase_uid: str(user.uid), full_name: str('Test User'),
      email: str(user.email), phone_number: str(phone), role: str(role),
      account_status: str('ACTIVE'),
    }, ['created_at', 'updated_at']),
    create(`AuthUidMappings/${user.uid}`, {
      user_document_id: str(user.uid), user_id: str(user.uid),
    }, ['created_at']),
    create(`AuthEmailReservations/${user.email}`, {
      firebase_uid: str(user.uid),
    }, ['created_at']),
  ];
  assert.equal((await commit(user, writes)).status, 200, `${role} registration`);
}

function property(ownerId, overrides = {}) {
  return {
    owner_id: str(ownerId), property_name: str('House'), address: str('Address'),
    contact_info: { mapValue: {} }, note: str(''), property_status: str('ACTIVE'),
    floor_count: { integerValue: '2' }, ...overrides,
  };
}

function createProperty(path, fields) {
  return {
    update: { name: document(path), fields },
    updateTransforms: [timestamp('created_at'), timestamp('updated_at')],
  };
}

function updateProperty(path, fields) {
  return {
    update: { name: document(path), fields },
    updateMask: { fieldPaths: Object.keys(fields) },
    currentDocument: { exists: true },
    updateTransforms: [timestamp('updated_at')],
  };
}

after(async () => deleteApp(app));

test('newly registered owner can query empty, create, read and update only their own property', async () => {
  await db.doc('AuthRegistrationSettings/owner').set({ enabled: true });
  await db.doc('AuthRegistrationSettings/tenant').set({ enabled: true });
  const owner = await account('flow-owner@example.invalid');
  const other = await account('flow-other@example.invalid');
  const tenant = await account('flow-tenant@example.invalid');
  const unverified = await account('flow-unverified@example.invalid', false);
  await register(owner, 'OWNER');
  await register(other, 'OWNER');
  await register(tenant, 'TENANT');
  await db.doc(`Users/${unverified.uid}`).set({
    user_id: unverified.uid, firebase_uid: unverified.uid, email: unverified.email,
    role: 'OWNER', account_status: 'ACTIVE',
  });
  await db.doc(`AuthUidMappings/${unverified.uid}`).set({
    user_document_id: unverified.uid, user_id: unverified.uid,
  });

  const empty = await query(owner, owner.uid);
  assert.equal(empty.status, 200);
  assert.deepEqual((await empty.json()).filter(row => row.document), []);

  assert.equal((await commit(owner, [createProperty('Properties/flow-home', property(owner.uid))])).status, 200);
  const created = await read(owner, 'Properties/flow-home');
  assert.equal(created.status, 200);
  assert.equal((await created.json()).fields.owner_id.stringValue, owner.uid);
  const ownList = await query(owner, owner.uid);
  assert.equal(ownList.status, 200);
  const ownDocuments = (await ownList.json()).filter(row => row.document);
  assert.equal(ownDocuments.length, 1);
  assert.equal(ownDocuments[0].document.name, document('Properties/flow-home'));
  assert.equal((await commit(owner, [updateProperty('Properties/flow-home', {
    property_name: str('Updated'), address: str('Updated address'),
    floor_count: { integerValue: '3' }, property_status: str('INACTIVE'),
  })])).status, 200);
  const updated = await read(owner, 'Properties/flow-home');
  assert.equal(updated.status, 200);
  const updatedFields = (await updated.json()).fields;
  assert.equal(updatedFields.property_name.stringValue, 'Updated');
  assert.equal(updatedFields.owner_id.stringValue, owner.uid);

  assert.equal((await commit(owner, [createProperty('Properties/forged-owner', property(other.uid))])).status, 403);
  assert.equal((await commit(owner, [updateProperty('Properties/flow-home', { owner_id: str(other.uid) })])).status, 403);
  assert.equal((await read(other, 'Properties/flow-home')).status, 403);
  assert.equal((await commit(other, [updateProperty('Properties/flow-home', { property_name: str('Stolen') })])).status, 403);
  assert.equal((await commit(tenant, [createProperty('Properties/tenant-home', property(tenant.uid))])).status, 403);
  assert.equal((await commit(tenant, [updateProperty('Properties/flow-home', { property_name: str('Tenant') })])).status, 403);
  assert.equal((await read(tenant, 'Properties/flow-home')).status, 403);
  assert.equal((await query(null, owner.uid)).status, 403);
  assert.equal((await read(null, 'Properties/flow-home')).status, 403);
  assert.equal((await commit(null, [createProperty('Properties/anonymous-home', property(owner.uid))])).status, 403);
  assert.equal((await commit(null, [updateProperty('Properties/flow-home', { property_name: str('Anonymous') })])).status, 403);
  assert.equal((await commit(unverified, [createProperty('Properties/unverified-home', property(unverified.uid))])).status, 403);
  assert.equal((await commit(owner, [{ delete: document('Properties/flow-home') }])).status, 403);

  const invalidCases = [
    ['blank-name', { property_name: str('   ') }],
    ['blank-address', { address: str('') }],
    ['long-name', { property_name: str('x'.repeat(121)) }],
    ['invalid-status', { property_status: str('OTHER') }],
    ['invalid-floor', { floor_count: { integerValue: '0' } }],
    ['excessive-floor', { floor_count: { integerValue: '201' } }],
    ['invalid-floor-type', { floor_count: str('2') }],
    ['unexpected-field', { extra: str('value') }],
    ['image-url-null', { image_url: { nullValue: null } }],
    ['contact', { contact_info: { mapValue: { fields: { value: str('x') } } } }],
    ['note', { note: str('unexpected') }],
  ];
  for (const [label, fields] of invalidCases) {
    assert.equal((await commit(owner, [createProperty(`Properties/invalid-${label}`, property(owner.uid, fields))])).status, 403, label);
  }
  const missingOwner = property(owner.uid);
  delete missingOwner.owner_id;
  assert.equal((await commit(owner, [createProperty('Properties/missing-owner', missingOwner)])).status, 403);
  const missingName = property(owner.uid);
  delete missingName.property_name;
  assert.equal((await commit(owner, [createProperty('Properties/missing-name', missingName)])).status, 403);
  assert.equal((await commit(owner, [{
    update: { name: document('Properties/forged-time'), fields: {
      ...property(owner.uid),
      created_at: { timestampValue: '2020-01-01T00:00:00Z' },
      updated_at: { timestampValue: '2020-01-01T00:00:00Z' },
    } },
  }])).status, 403);
  assert.equal((await commit(owner, [updateProperty('Properties/flow-home', { property_name: str(' ') })])).status, 403);
  assert.equal((await commit(owner, [updateProperty('Properties/flow-home', { extra: str('value') })])).status, 403);
  assert.equal((await commit(owner, [updateProperty('Properties/flow-home', { image_url: str('https://example.invalid/a.jpg') })])).status, 403);
  assert.equal((await commit(owner, [updateProperty('Properties/flow-home', { created_at: { timestampValue: '2020-01-01T00:00:00Z' } })])).status, 403);
  assert.equal((await commit(owner, [{
    update: { name: document('Properties/flow-home'), fields: {} },
    updateMask: { fieldPaths: ['property_name'] },
    updateTransforms: [timestamp('updated_at')],
  }])).status, 403);
  await db.doc(`Users/${owner.uid}`).update({ account_status: 'DISABLED' });
  assert.equal((await commit(owner, [createProperty('Properties/disabled-owner', property(owner.uid))])).status, 403);
  assert.equal((await commit(owner, [updateProperty('Properties/flow-home', { property_name: str('Disabled') })])).status, 403);
  await db.doc(`Users/${owner.uid}`).update({ account_status: 'ACTIVE' });

  await db.doc('Properties/existing-image').set({
    owner_id: owner.uid, property_name: 'House', address: 'Address',
    property_status: 'ACTIVE', image_url: 'https://example.invalid/old.jpg',
  });
  assert.equal((await commit(owner, [updateProperty('Properties/existing-image', { property_name: str('Edited') })])).status, 200);
  const existingImage = await read(owner, 'Properties/existing-image');
  assert.equal((await existingImage.json()).fields.image_url.stringValue, 'https://example.invalid/old.jpg');
  assert.equal((await commit(owner, [updateProperty('Properties/existing-image', { image_url: { nullValue: null } })])).status, 403);

  await db.doc('Rooms/flow-room').set({ property_id: 'flow-home' });
  assert.equal((await read(owner, 'Rooms/flow-room')).status, 200,
    'an Owner can read a Room belonging to the Owner\'s Property');
  assert.equal((await read(owner, 'Rooms')).status, 403);
  assert.equal((await commit(owner, [createProperty('Rooms/flow-room-new', property(owner.uid))])).status, 403);
  assert.equal((await commit(owner, [updateProperty('Rooms/flow-room', { property_id: str('flow-home') })])).status, 403);
  assert.equal((await commit(owner, [{ delete: document('Rooms/flow-room') }])).status, 403);
});
