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
  throw new Error('Tests require the demo-rentflow Firestore and Auth emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const str = value => ({ stringValue: value });
const time = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });
const name = path => `${root}/${path}`;
const contractRules = process.env.CONTRACT_RULES === '1';
const serviceRules = process.env.SERVICE_RULES === '1';
const headers = user => ({
  'Content-Type': 'application/json',
  ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
});
const read = (user, path) => fetch(`${url}/${path}`, { headers: headers(user) });
const commit = (user, writes) => fetch(`${url}:commit`, {
  method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
});
const query = (user, propertyId) => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user),
  body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: 'Rooms' }],
    where: { fieldFilter: {
      field: { fieldPath: 'property_id' }, op: 'EQUAL', value: str(propertyId),
    } },
  } }),
});
function create(path, fields) {
  return {
    update: { name: name(path), fields },
    currentDocument: { exists: false },
    updateTransforms: [time('created_at'), time('updated_at')],
  };
}
function update(path, fields) {
  return {
    update: { name: name(path), fields },
    updateMask: { fieldPaths: Object.keys(fields) },
    currentDocument: { exists: true },
    updateTransforms: [time('updated_at')],
  };
}
const room = (id, overrides = {}) => ({
  property_id: str(id), room_number: str('A01'), area: { doubleValue: 30.5 },
  base_rent: { integerValue: '1000000' }, room_status: str('AVAILABLE'),
  note: str(''), ...overrides,
});
function createRoom(roomId, propertyId, uid, overrides = {}) {
  const writes = [create(`Rooms/${roomId}`, room(propertyId, overrides))];
  if (contractRules) {
    writes.push({
      update: { name: name(`ContractRoomLocks/${roomId}`), fields: {
        owner_id: str(uid), property_id: str(propertyId), room_id: str(roomId),
        contract_id: { nullValue: null },
      } },
      currentDocument: { exists: false },
      updateTransforms: [time('updated_at')],
    });
  }
  return writes;
}
async function account(email, role = 'OWNER', verified = true, status = 'ACTIVE') {
  const password = 'Test-only-password-42!';
  const user = await auth.createUser({ email, password, emailVerified: verified });
  await db.doc(`Users/${user.uid}`).set({
    user_id: user.uid, firebase_uid: user.uid, email, full_name: 'Emulator User',
    phone_number: '', role, account_status: status,
  });
  await db.doc(`AuthUidMappings/${user.uid}`).set({
    user_document_id: user.uid, user_id: user.uid,
  });
  const response = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }) },
  );
  assert.equal(response.status, 200);
  return { uid: user.uid, token: (await response.json()).idToken };
}

let owner, other, tenant, unverified, disabled;
before(async () => {
  owner = await account('room-owner@example.invalid');
  other = await account('room-other@example.invalid');
  tenant = await account('room-tenant@example.invalid', 'TENANT');
  unverified = await account('room-unverified@example.invalid', 'OWNER', false);
  disabled = await account('room-disabled@example.invalid', 'OWNER', true, 'DISABLED');
  const property = uid => ({
    owner_id: uid, property_name: 'Nhà thử', address: 'Địa chỉ thử', property_status: 'ACTIVE',
  });
  await db.doc('Properties/room-home').set(property(owner.uid));
  await db.doc('Properties/room-empty').set(property(owner.uid));
  await db.doc('Properties/room-other-home').set(property(other.uid));
  await db.doc('Rooms/room-other').set({
    property_id: 'room-other-home', room_number: 'B01', area: 30, base_rent: 1,
    room_status: 'AVAILABLE', note: '',
  });
  if (serviceRules) {
    await db.doc('Services/room-owner-service').set({
      owner_id: owner.uid, service_name: 'Owner service', service_status: 'ACTIVE',
    });
    await db.doc('Services/room-other-service').set({
      owner_id: other.uid, service_name: 'Other owner service', service_status: 'ACTIVE',
    });
  }
});
after(async () => deleteApp(app));

test('owner queries empty owned property and creates, reads and updates a room', async () => {
  const empty = await query(owner, 'room-empty');
  assert.equal(empty.status, 200);
  assert.deepEqual((await empty.json()).filter(row => row.document), []);
  assert.equal((await commit(owner, createRoom('room-owned', 'room-home', owner.uid))).status, 200);
  assert.equal((await read(owner, 'Rooms/room-owned')).status, 200);
  const list = await query(owner, 'room-home');
  assert.equal(list.status, 200);
  assert.equal((await list.json()).filter(row => row.document).length, 1);
  assert.equal((await commit(owner, [update('Rooms/room-owned', {
    room_number: str('A02'), area: { doubleValue: 31.25 },
  })])).status, 200);
  assert.equal((await commit(owner, [update('Rooms/room-owned', {
    room_status: str('MAINTENANCE'),
  })])).status, 200);
  const data = (await db.doc('Rooms/room-owned').get()).data();
  assert.equal(data.property_id, 'room-home');
  assert.equal(data.area, 31.25);
  assert.equal(data.room_status, 'MAINTENANCE');
  assert.equal('floor' in data, false);
  assert.equal('room_type' in data, false);
});

test('contract room lock rules coexist with owner-scoped Service reads', async () => {
  if (!contractRules) return;
  assert.equal((await commit(owner, [create('Rooms/missing-lock', room('room-home'))])).status, 403);
  assert.equal((await db.doc('Rooms/missing-lock').get()).exists, false);
  if (serviceRules) {
    assert.equal((await read(owner, 'Services/room-owner-service')).status, 200);
    assert.equal((await read(owner, 'Services/room-other-service')).status, 403);
    const ownServices = await fetch(`${url}:runQuery`, {
      method: 'POST', headers: headers(owner),
      body: JSON.stringify({ structuredQuery: {
        from: [{ collectionId: 'Services' }],
        where: { fieldFilter: {
          field: { fieldPath: 'owner_id' }, op: 'EQUAL', value: str(owner.uid),
        } },
      } }),
    });
    assert.equal(ownServices.status, 200);
    assert.equal((await ownServices.json()).filter(row => row.document).length, 1);
    const otherServices = await fetch(`${url}:runQuery`, {
      method: 'POST', headers: headers(owner),
      body: JSON.stringify({ structuredQuery: {
        from: [{ collectionId: 'Services' }],
        where: { fieldFilter: {
          field: { fieldPath: 'owner_id' }, op: 'EQUAL', value: str(other.uid),
        } },
      } }),
    });
    assert.equal(otherServices.status, 403);
  } else {
    const services = await fetch(`${url}:runQuery`, {
      method: 'POST', headers: headers(owner),
      body: JSON.stringify({ structuredQuery: {
        from: [{ collectionId: 'Services' }],
        where: { fieldFilter: {
          field: { fieldPath: 'owner_id' }, op: 'EQUAL', value: str(owner.uid),
        } },
      } }),
    });
    assert.equal(services.status, 403);
  }
});

test('other owners, tenants, unauthenticated and invalid profiles cannot manage rooms', async () => {
  for (const user of [other, tenant, null, unverified, disabled]) {
    assert.equal((await read(user, 'Rooms/room-owned')).status, 403);
    assert.equal((await query(user, 'room-home')).status, 403);
    assert.equal((await commit(user, createRoom('denied', 'room-home', owner.uid))).status, 403);
    assert.equal((await commit(user, [update('Rooms/room-owned', { note: str('denied') })])).status, 403);
  }
  assert.equal((await read(owner, 'Rooms/room-other')).status, 403);
  assert.equal((await query(owner, 'room-other-home')).status, 403);
  assert.equal((await commit(owner, [update('Rooms/room-other', { note: str('denied') })])).status, 403);
});

test('cannot create for another or missing property, move, delete or query all rooms', async () => {
  assert.equal((await commit(owner, createRoom('forged', 'room-other-home', owner.uid))).status, 403);
  assert.equal((await commit(owner, createRoom('missing', 'no-such-property', owner.uid))).status, 403);
  assert.equal((await commit(owner, [update('Rooms/room-owned', {
    property_id: str('room-other-home'),
  })])).status, 403);
  assert.equal((await commit(owner, [{ delete: name('Rooms/room-owned') }])).status, 403);
  const all = await fetch(`${url}:runQuery`, {
    method: 'POST', headers: headers(owner),
    body: JSON.stringify({ structuredQuery: { from: [{ collectionId: 'Rooms' }] } }),
  });
  assert.equal(all.status, 403);
});

test('validates room data and preserves existing unrelated fields', async () => {
  for (const invalid of [
    { room_number: str(' ') }, { area: { doubleValue: -1 } },
    { base_rent: { doubleValue: 1.5 } }, { room_status: str('INVALID') },
    { floor: { integerValue: '-1' } }, { owner_id: str(owner.uid) },
  ]) {
    assert.equal((await commit(owner, createRoom('invalid', 'room-home', owner.uid, invalid))).status, 403);
  }
  await db.doc('Rooms/room-owned').update({ floor: 2, room_type: 'Legacy', other_field: 'kept' });
  assert.equal((await commit(owner, [update('Rooms/room-owned', { note: str('updated') })])).status, 200);
  const data = (await db.doc('Rooms/room-owned').get()).data();
  assert.equal(data.floor, 2);
  assert.equal(data.room_type, 'Legacy');
  assert.equal(data.other_field, 'kept');
  assert.equal((await commit(owner, [update('Rooms/room-owned', { floor: { integerValue: '999' } })])).status, 403);
});

test('room utility billing configuration accepts only supported calculation modes', async () => {
  const validRoom = room('room-home', {
    electricity_billing_mode: str('BY_KWH'),
    water_billing_mode: str('BY_M3'),
  });
  assert.equal(
    (await commit(owner, createRoom('room-utility-modes', 'room-home', owner.uid, {
      electricity_billing_mode: validRoom.electricity_billing_mode,
      water_billing_mode: validRoom.water_billing_mode,
    }))).status,
    200,
  );
  assert.equal(
    (await commit(owner, [update('Rooms/room-utility-modes', {
      electricity_billing_mode: str('FIXED_PER_ROOM'),
      water_billing_mode: str('BY_PERSON'),
    })])).status,
    200,
  );
  const saved = (await db.doc('Rooms/room-utility-modes').get()).data();
  assert.equal(saved.electricity_billing_mode, 'FIXED_PER_ROOM');
  assert.equal(saved.water_billing_mode, 'BY_PERSON');
  for (const invalid of [
    { electricity_billing_mode: str('BY_PERSON') },
    { water_billing_mode: str('BY_KWH') },
    { electricity_billing_mode: str('UNRECOGNIZED') },
    { water_billing_mode: str('UNRECOGNIZED') },
  ]) {
    assert.equal(
      (await commit(owner, [update('Rooms/room-utility-modes', invalid)])).status,
      403,
    );
  }
});

test('existing Property and profile permissions remain intact', async () => {
  const fields = {
    owner_id: str(owner.uid), property_name: str('New house'), address: str('Address'),
    contact_info: { mapValue: {} }, note: str(''), property_status: str('ACTIVE'),
  };
  assert.equal((await commit(owner, [create('Properties/room-created-home', fields)])).status, 200);
  assert.equal((await read(owner, 'Properties/room-created-home')).status, 200);
  assert.equal((await commit(owner, [update('Properties/room-created-home', {
    property_name: str('Updated'),
  })])).status, 200);
  assert.equal((await read(other, 'Properties/room-created-home')).status, 403);
  assert.equal((await commit(owner, [update('Properties/room-created-home', {
    owner_id: str(other.uid),
  })])).status, 403);
  assert.equal((await commit(owner, [{ delete: name('Properties/room-created-home') }])).status, 403);
  assert.equal((await read(owner, `Users/${owner.uid}`)).status, 200);
  assert.equal((await read(other, `Users/${owner.uid}`)).status, 403);
});
