'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const { createHash } = require('node:crypto');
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
const int = value => ({ integerValue: String(value) });
const now = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });
const name = path => `${root}/${path}`;
const headers = user => ({
  'Content-Type': 'application/json',
  ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
});
const read = (user, path) => fetch(`${url}/${path}`, { headers: headers(user) });
const commit = (user, writes) => fetch(`${url}:commit`, {
  method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
});
const query = (user, collection, field, value) => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user),
  body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: collection }],
    where: { fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: str(value) } },
  } }),
});
const create = (path, fields, transforms) => ({
  update: { name: name(path), fields },
  currentDocument: { exists: false },
  updateTransforms: transforms.map(now),
});
const update = (path, fields) => ({
  update: { name: name(path), fields },
  updateMask: { fieldPaths: Object.keys(fields) },
  currentDocument: { exists: true },
  updateTransforms: [now('updated_at')],
});

async function account(email, role = 'OWNER') {
  const password = 'Test-only-password-42!';
  const user = await auth.createUser({ email, password, emailVerified: true });
  await db.doc(`Users/${user.uid}`).set({
    user_id: user.uid, firebase_uid: user.uid, email, full_name: 'Emulator User',
    phone_number: '', role, account_status: 'ACTIVE',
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
const hash = createHash('sha256').update('0901234567').digest('hex');
function tenantFields(uid, id, contractId) {
  return {
    tenant_id: str(id), owner_id: str(uid), user_id: { nullValue: null },
    full_name: str('Test Tenant'), phone_number: str('0901234567'),
    phone_index_hash: str(hash), created_for_contract_id: str(contractId),
    email: str(''), identity_info: { mapValue: {} },
  };
}
function contractFields(uid, propertyId, roomId, tenantId) {
  return {
    owner_id: str(uid), property_id: str(propertyId), room_id: str(roomId),
    tenant_id: str(tenantId), representative_tenant_id: str(tenantId),
    contract_status: str('ACTIVE'), end_date: { timestampValue: new Date(Date.now() + 86400000 * 365).toISOString() },
    move_out_date: { nullValue: null }, monthly_rent: int(3000000),
    deposit_amount: int(1000000), note: str(''), created_by: str(uid),
  };
}
function writes(uid, propertyId, roomId, tenantId, contractId, includeTenant = true) {
  const changes = [];
  if (includeTenant) {
    changes.push(create(`Tenants/${tenantId}`, tenantFields(uid, tenantId, contractId), ['created_at', 'updated_at']));
    changes.push(create(`OwnerTenantPhoneIndexes/${uid}/phones/${hash}`, { tenant_id: str(tenantId) }, ['created_at']));
  }
  changes.push(create(`Contracts/${contractId}`, contractFields(uid, propertyId, roomId, tenantId),
    ['start_date', 'move_in_date', 'signed_at', 'created_at', 'updated_at']));
  changes.push(create(`ContractBillingSummaries/${contractId}`, {
    contract_id: str(contractId), owner_id: str(uid), unpaid_invoice_count: int(0),
    initialized: { booleanValue: true }, schema_version: int(2),
    last_operation_type: str('CONTRACT_CREATED'), last_operation_id: str(contractId),
    last_invoice_id: str(''),
  }, ['updated_at']));
  changes.push(update(`ContractRoomLocks/${roomId}`, {
    owner_id: str(uid), property_id: str(propertyId), room_id: str(roomId), contract_id: str(contractId),
  }));
  changes.push(update(`Rooms/${roomId}`, { room_status: str('OCCUPIED') }));
  return changes;
}

let owner, other, tenant;
before(async () => {
  owner = await account('contract-owner@example.invalid');
  other = await account('contract-other@example.invalid');
  tenant = await account('contract-tenant@example.invalid', 'TENANT');
  for (const [id, uid] of [['owned', owner.uid], ['other', other.uid]]) {
    await db.doc(`Properties/${id}`).set({
      owner_id: uid, property_name: 'Home', address: 'Address', property_status: 'ACTIVE',
    });
  }
  for (const [id, property] of [['room1', 'owned'], ['room2', 'owned'], ['race', 'owned'],
    ['blocked', 'owned'], ['legacy', 'owned'], ['unreviewed', 'owned'],
    ['approved-old', 'owned'], ['other-old', 'other'], ['other-room', 'other'],
    ['duplicate-room', 'owned'], ['unindexed-room', 'owned']]) {
    await db.doc(`Rooms/${id}`).set({
      property_id: property, room_number: id, area: 20, base_rent: 3000000,
      room_status: 'AVAILABLE', note: '',
    });
    if (!['unreviewed', 'approved-old', 'other-old'].includes(id)) {
      await db.doc(`ContractRoomLocks/${id}`).set({
        owner_id: property === 'owned' ? owner.uid : other.uid,
        property_id: property, room_id: id, contract_id: null, updated_at: new Date(),
      });
    }
  }
  await db.doc('Properties/archived-property').set({
    owner_id: owner.uid, property_name: 'Archived', address: 'Address', property_status: 'INACTIVE',
  });
  await db.doc('Rooms/inactive-property-room').set({
    property_id: 'archived-property', room_number: 'inactive', area: 20, base_rent: 3000000,
    room_status: 'AVAILABLE', note: '',
  });
  await db.doc('ContractRoomLocks/inactive-property-room').set({
    owner_id: owner.uid, property_id: 'archived-property', room_id: 'inactive-property-room', contract_id: null,
  });
  await db.doc('Rooms/archived-room').set({
    property_id: 'owned', room_number: 'archived', area: 20, base_rent: 3000000,
    room_status: 'AVAILABLE', note: '', archived_at: new Date(), archived_by: owner.uid,
  });
  await db.doc('ContractRoomLocks/archived-room').set({
    owner_id: owner.uid, property_id: 'owned', room_id: 'archived-room', contract_id: null,
  });
  await db.doc('Contracts/legacy-contract').set({
    room_id: 'legacy', tenant_id: 'legacy-tenant', contract_status: 'ACTIVE',
    end_date: new Date(Date.now() + 86400000),
  });
  await db.doc('ContractRoomLocks/legacy').update({ contract_id: 'legacy-contract' });
  await db.doc('Tenants/legacy-unowned').set({
    tenant_id: 'legacy-unowned', user_id: null, full_name: 'Legacy Tenant',
    phone_number: '0901234567', identity_info: {},
  });
  for (const [roomId, uid, propertyId] of [
    ['approved-old', owner.uid, 'owned'], ['other-old', other.uid, 'other'],
    ['missing-room', owner.uid, 'owned'],
  ]) {
    await db.doc(`ContractRoomLockAuthorizations/${roomId}`).set({
      room_id: roomId, owner_id: uid, property_id: propertyId,
      status: 'NO_ACTIVE_CONTRACT', reviewed_at: new Date(),
    });
  }
});
after(async () => deleteApp(app));

test('archived rooms and inactive properties cannot receive a new contract through Client SDK', async () => {
  const archivedRoom = await commit(owner, writes(owner.uid, 'owned', 'archived-room', 'archived-tenant', 'archived-contract'));
  assert.equal(archivedRoom.status, 403);
  const inactiveProperty = await commit(owner, writes(owner.uid, 'archived-property', 'inactive-property-room', 'inactive-tenant', 'inactive-contract'));
  assert.equal(inactiveProperty.status, 403);
  assert.equal((await db.doc('Rooms/archived-room').get()).get('room_status'), 'AVAILABLE');
  assert.equal((await db.doc('Rooms/inactive-property-room').get()).get('room_status'), 'AVAILABLE');
});

test('owner creates and reuses a tenant atomically with linked contracts', async () => {
  assert.equal((await read(owner, 'Tenants/legacy-unowned')).status, 403);
  assert.equal((await read(owner, `OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash}`)).status, 404);
  const first = await commit(owner, writes(owner.uid, 'owned', 'room1', 'person1', 'contract1'));
  assert.equal(first.status, 200, await first.text());
  const data = (await db.doc('Contracts/contract1').get()).data();
  assert.equal(data.tenant_id, 'person1');
  assert.equal(data.room_id, 'room1');
  assert.equal(data.property_id, 'owned');
  assert.equal((await db.doc('Rooms/room1').get()).get('room_status'), 'OCCUPIED');
  assert.equal((await db.doc('Tenants/person1').get()).get('user_id'), null);
  const legacy = (await db.doc('Tenants/legacy-unowned').get()).data();
  assert.equal('owner_id' in legacy, false);
  assert.deepEqual(legacy.identity_info, {});
  assert.equal(legacy.user_id, null);
  const second = await commit(owner, writes(owner.uid, 'owned', 'room2', 'person1', 'contract2', false));
  assert.equal(second.status, 200, await second.text());
  const list = await query(owner, 'Contracts', 'room_id', 'room1');
  assert.equal(list.status, 200);
  assert.equal((await list.json()).filter(row => row.document).length, 1);
  assert.equal((await read(owner, 'Contracts/contract1')).status, 200);
  assert.equal((await read(owner, 'Tenants/person1')).status, 200);
});

test('other owners, tenants and unauthenticated clients cannot access owner data', async () => {
  for (const user of [other, tenant, null]) {
    assert.equal((await read(user, 'Contracts/contract1')).status, 403);
    assert.equal((await query(user, 'Contracts', 'room_id', 'room1')).status, 403);
    assert.equal((await read(user, 'Tenants/person1')).status, 403);
    assert.equal((await read(user, `OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash}`)).status, 403);
    assert.equal((await commit(user, writes(owner.uid, 'owned', 'blocked', 'denied', 'denied'))).status, 403);
  }
  assert.equal((await commit(owner, writes(owner.uid, 'other', 'other-room', 'forged', 'forged'))).status, 403);
  assert.equal((await read(owner, `Users/${other.uid}`)).status, 403);
});

test('failed batches do not leave tenant or contract, and simultaneous saves cannot both succeed', async () => {
  const lockBefore = (await db.doc('ContractRoomLocks/blocked').get()).data();
  const invalid = writes(owner.uid, 'owned', 'blocked', 'invalid-person', 'invalid-contract');
  const unusedHash = createHash('sha256').update('0907654321').digest('hex');
  invalid[0].update.fields.phone_number = str('0907654321');
  invalid[0].update.fields.phone_index_hash = str(unusedHash);
  invalid[1].update.name = name(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${unusedHash}`);
  invalid[2].update.fields.monthly_rent = int(-1);
  assert.equal((await commit(owner, invalid)).status, 403);
  assert.equal((await db.doc('Tenants/invalid-person').get()).exists, false);
  assert.equal((await db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${unusedHash}`).get()).exists, false);
  assert.equal((await db.doc('Contracts/invalid-contract').get()).exists, false);
  assert.equal((await db.doc('Rooms/blocked').get()).get('room_status'), 'AVAILABLE');
  assert.deepEqual((await db.doc('ContractRoomLocks/blocked').get()).data(), lockBefore);
  const results = await Promise.all([
    commit(owner, writes(owner.uid, 'owned', 'race', 'person1', 'race1', false)),
    commit(owner, writes(owner.uid, 'owned', 'race', 'person1', 'race2', false)),
  ]);
  assert.equal(results.filter(result => result.status === 200).length, 1);
  assert.equal((await db.collection('Contracts').where('room_id', '==', 'race').get()).size, 1);
});

test('simultaneous creation for the same phone in different rooms produces one tenant', async () => {
  const phone = '0909999999';
  const phoneHash = createHash('sha256').update(phone).digest('hex');
  for (const id of ['phone-race1', 'phone-race2']) {
    await db.doc(`Rooms/${id}`).set({
      property_id: 'owned', room_number: id, area: 20,
      base_rent: 3000000, room_status: 'AVAILABLE', note: '',
    });
    await db.doc(`ContractRoomLocks/${id}`).set({
      owner_id: owner.uid, property_id: 'owned', room_id: id,
      contract_id: null, updated_at: new Date(),
    });
  }
  const batches = ['phone-race1', 'phone-race2'].map(id => {
    const batch = writes(owner.uid, 'owned', id, `tenant-${id}`, `contract-${id}`);
    batch[0].update.fields.phone_number = str(phone);
    batch[0].update.fields.phone_index_hash = str(phoneHash);
    batch[1].update.name = name(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${phoneHash}`);
    return batch;
  });
  const results = await Promise.all(batches.map(batch => commit(owner, batch)));
  assert.equal(results.filter(result => result.status === 200).length, 1);
  const index = await db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${phoneHash}`).get();
  assert.equal(index.exists, true);
  const tenants = await db.collection('Tenants').where('owner_id', '==', owner.uid).get();
  const matching = tenants.docs.filter(doc => doc.get('phone_number') === phone);
  assert.equal(matching.length, 1);
  assert.equal(index.get('tenant_id'), matching[0].id);
  for (let i = 0; i < results.length; i++) {
    const id = `phone-race${i + 1}`;
    const success = results[i].status === 200;
    assert.equal((await db.doc(`Contracts/contract-${id}`).get()).exists, success);
    assert.equal((await db.doc(`Tenants/tenant-${id}`).get()).exists, success);
    assert.equal((await db.doc(`Rooms/${id}`).get()).get('room_status'), success ? 'OCCUPIED' : 'AVAILABLE');
    assert.equal((await db.doc(`ContractRoomLocks/${id}`).get()).get('contract_id'), success ? `contract-${id}` : null);
  }
});

test('phone indexes are owner-scoped and cannot be changed or deleted', async () => {
  const indexPath = `OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash}`;
  assert.equal((await read(owner, indexPath)).status, 200);
  assert.equal((await read(other, indexPath)).status, 403);
  assert.equal((await read(tenant, indexPath)).status, 403);
  assert.equal((await commit(owner, [update(indexPath, { tenant_id: str('forged') })])).status, 403);
  assert.equal((await commit(owner, [{ delete: name(indexPath) }])).status, 403);
  assert.equal((await db.doc(indexPath).get()).get('tenant_id'), 'person1');
});

test('only an audited old room can be initialized with an empty lock by its owner', async () => {
  const emptyLock = (id, uid, propertyId) => create(`ContractRoomLocks/${id}`, {
    owner_id: str(uid), property_id: str(propertyId), room_id: str(id),
    contract_id: { nullValue: null },
  }, ['updated_at']);
  const forgedAuthorization = create('ContractRoomLockAuthorizations/unreviewed', {
    owner_id: str(owner.uid), property_id: str('owned'), room_id: str('unreviewed'),
    status: str('NO_ACTIVE_CONTRACT'),
  }, []);
  assert.equal((await commit(owner, [forgedAuthorization])).status, 403);
  assert.equal((await read(owner, 'ContractRoomLockAuthorizations/approved-old')).status, 403);
  assert.equal((await commit(owner, [emptyLock('unreviewed', owner.uid, 'owned')])).status, 403);
  assert.equal((await commit(owner, [emptyLock('other-old', owner.uid, 'other')])).status, 403);
  assert.equal((await commit(owner, [emptyLock('missing-room', owner.uid, 'owned')])).status, 403);
  assert.equal((await commit(owner, [emptyLock('approved-old', other.uid, 'owned')])).status, 403);
  assert.equal((await commit(tenant, [emptyLock('approved-old', owner.uid, 'owned')])).status, 403);
  assert.equal((await commit(null, [emptyLock('approved-old', owner.uid, 'owned')])).status, 403);
  const wrongContract = emptyLock('approved-old', owner.uid, 'owned');
  wrongContract.update.fields.contract_id = str('forged');
  assert.equal((await commit(owner, [wrongContract])).status, 403);
  const wrongTimestamp = create('ContractRoomLocks/approved-old', {
    owner_id: str(owner.uid), property_id: str('owned'), room_id: str('approved-old'),
    contract_id: { nullValue: null }, updated_at: { timestampValue: '2020-01-01T00:00:00Z' },
  }, []);
  assert.equal((await commit(owner, [wrongTimestamp])).status, 403);
  const initial = await commit(owner, [emptyLock('approved-old', owner.uid, 'owned')]);
  assert.equal(initial.status, 200, await initial.text());
  const lock = (await db.doc('ContractRoomLocks/approved-old').get()).data();
  assert.equal(lock.owner_id, owner.uid);
  assert.equal(lock.property_id, 'owned');
  assert.equal(lock.room_id, 'approved-old');
  assert.equal(lock.contract_id, null);
  assert.ok(lock.updated_at.toDate() <= new Date());
  assert.equal((await commit(owner, [emptyLock('approved-old', owner.uid, 'owned')])).status, 409);

  const results = await Promise.all([
    commit(owner, writes(owner.uid, 'owned', 'approved-old', 'person1', 'old-race1', false)),
    commit(owner, writes(owner.uid, 'owned', 'approved-old', 'person1', 'old-race2', false)),
  ]);
  assert.equal(results.filter(result => result.status === 200).length, 1);
  assert.equal((await db.collection('Contracts').where('room_id', '==', 'approved-old').get()).size, 1);
});

test('an active contract lock cannot be reset to empty', async () => {
  const lock = db.doc('ContractRoomLocks/legacy');
  const before = (await lock.get()).data();
  assert.equal((await commit(owner, [update('ContractRoomLocks/legacy', {
    contract_id: { nullValue: null },
  })])).status, 403);
  assert.deepEqual((await lock.get()).data(), before);
});

for (const [suffix, overrides] of [
  ['wrong-owner', { owner_id: () => other.uid }],
  ['wrong-property', { property_id: 'other' }],
  ['missing-reviewed', { reviewed_at: undefined }],
  ['wrong-status', { status: 'ACTIVE' }],
  ['missing-authorization', null],
]) {
  test(`old room lock initialization denies authorization ${suffix}`, async () => {
    const valid = {
      owner_id: owner.uid, property_id: 'owned', status: 'NO_ACTIVE_CONTRACT',
      reviewed_at: new Date(),
    };
    const roomId = `invalid-auth-${suffix}`;
    await db.doc(`Rooms/${roomId}`).set({
      property_id: 'owned', room_number: roomId, area: 20,
      base_rent: 3000000, room_status: 'AVAILABLE', note: '',
    });
    if (overrides !== null) {
      const values = Object.fromEntries(Object.entries(overrides).map(
        ([key, value]) => [key, typeof value === 'function' ? value() : value],
      ));
      const authorization = { ...valid, room_id: roomId, ...values };
      if (authorization.reviewed_at === undefined) delete authorization.reviewed_at;
      await db.doc(`ContractRoomLockAuthorizations/${roomId}`).set(authorization);
    }
    const lock = create(`ContractRoomLocks/${roomId}`, {
      owner_id: str(owner.uid), property_id: str('owned'), room_id: str(roomId),
      contract_id: { nullValue: null },
    }, ['updated_at']);
    assert.equal((await commit(owner, [lock])).status, 403, suffix);
    assert.equal((await db.doc(`ContractRoomLocks/${roomId}`).get()).exists, false, suffix);
  });
}

test('owner cannot create or modify lock authorizations', async () => {
  assert.equal((await commit(owner, [update('ContractRoomLockAuthorizations/approved-old', {
    status: str('NO_ACTIVE_CONTRACT'),
  })])).status, 403);
  assert.equal((await commit(owner, [create('ContractRoomLockAuthorizations/forged', {
    owner_id: str(owner.uid), property_id: str('owned'), room_id: str('forged'),
    status: str('NO_ACTIVE_CONTRACT'),
  }, ['reviewed_at'])])).status, 403);
});

test('active and foreign room locks cannot be deleted or replaced', async () => {
  const legacyLock = (await db.doc('ContractRoomLocks/legacy').get()).data();
  const foreignLock = (await db.doc('ContractRoomLocks/other-room').get()).data();
  assert.equal((await commit(owner, [{ delete: name('ContractRoomLocks/legacy') }])).status, 403);
  assert.equal((await commit(owner, [update('ContractRoomLocks/other-room', {
    owner_id: str(owner.uid), contract_id: str('forged'),
  })])).status, 403);
  assert.deepEqual((await db.doc('ContractRoomLocks/legacy').get()).data(), legacyLock);
  assert.deepEqual((await db.doc('ContractRoomLocks/other-room').get()).data(), foreignLock);
  assert.equal((await commit(owner, writes(owner.uid, 'owned', 'unreviewed', 'person1', 'missing-lock', false))).status, 403);
  assert.equal((await commit(owner, writes(owner.uid, 'owned', 'legacy', 'person1', 'active-lock', false))).status, 403);
  assert.equal((await db.doc('Contracts/missing-lock').get()).exists, false);
  assert.equal((await db.doc('Contracts/active-lock').get()).exists, false);
});

test('rules reject reuse of owner-owned tenant without an index', async () => {
  await db.doc('Tenants/owned-unindexed').set({
    tenant_id: 'owned-unindexed', owner_id: owner.uid, user_id: null,
    full_name: 'Unindexed', phone_number: '0905555555',
    phone_index_hash: createHash('sha256').update('0905555555').digest('hex'),
  });
  const reused = await commit(owner, writes(owner.uid, 'owned', 'unindexed-room', 'owned-unindexed', 'unindexed-contract', false));
  assert.equal(reused.status, 403);
  assert.equal((await db.doc('Contracts/unindexed-contract').get()).exists, false);
  assert.equal((await db.doc('Rooms/unindexed-room').get()).get('room_status'), 'AVAILABLE');
});

test('forged hashes cannot create duplicate phones for the same owner', async () => {
  const forgedHash = 'f'.repeat(64);
  const duplicate = writes(owner.uid, 'owned', 'duplicate-room', 'duplicate-person', 'duplicate-phone');
  duplicate[0].update.fields.phone_index_hash = str(forgedHash);
  duplicate[1].update.name = name(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${forgedHash}`);
  const result = await commit(owner, duplicate);
  assert.equal(result.status, 403, await result.text());
  assert.equal((await db.doc('Tenants/duplicate-person').get()).exists, false);
  assert.equal((await db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${forgedHash}`).get()).exists, false);
  assert.equal((await db.doc('Contracts/duplicate-phone').get()).exists, false);
  assert.equal((await db.doc('Rooms/duplicate-room').get()).get('room_status'), 'AVAILABLE');
  assert.equal((await db.doc('ContractRoomLocks/duplicate-room').get()).get('contract_id'), null);
});

test('an existing tenant and index with a matching forged hash cannot be reused', async () => {
  const forgedHash = 'e'.repeat(64);
  await db.doc('Tenants/forged-index-tenant').set({
    tenant_id: 'forged-index-tenant', owner_id: owner.uid,
    phone_number: '0901010101', phone_index_hash: forgedHash,
  });
  await db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${forgedHash}`).set({
    tenant_id: 'forged-index-tenant', created_at: new Date(),
  });
  assert.equal((await commit(owner, writes(
    owner.uid, 'owned', 'duplicate-room', 'forged-index-tenant', 'forged-reuse', false,
  ))).status, 403);
  assert.equal((await db.doc('Contracts/forged-reuse').get()).exists, false);
  assert.equal((await db.doc('ContractRoomLocks/duplicate-room').get()).get('contract_id'), null);
});

for (const [scenario, phone] of [
  ['missing-tenant', '0901000001'], ['foreign-tenant', '0901000002'],
  ['mismatched-tenant', '0901000003'], ['foreign-index', '0901000004'],
]) {
  test(`tenant reuse rejects phone index ${scenario}`, async () => {
    const roomId = `index-${scenario}`;
    const tenantId = `tenant-${scenario}`;
    const phoneHash = createHash('sha256').update(phone).digest('hex');
    await db.doc(`Rooms/${roomId}`).set({
      property_id: 'owned', room_number: roomId, area: 20, base_rent: 3000000,
      room_status: 'AVAILABLE', note: '',
    });
    await db.doc(`ContractRoomLocks/${roomId}`).set({
      owner_id: owner.uid, property_id: 'owned', room_id: roomId,
      contract_id: null, updated_at: new Date(),
    });
    if (scenario !== 'missing-tenant') {
      await db.doc(`Tenants/${tenantId}`).set({
        tenant_id: tenantId, owner_id: scenario === 'foreign-tenant' ? other.uid : owner.uid,
        phone_number: phone, phone_index_hash: phoneHash,
      });
    }
    const indexOwner = scenario === 'foreign-index' ? other.uid : owner.uid;
    await db.doc(`OwnerTenantPhoneIndexes/${indexOwner}/phones/${phoneHash}`).set({
      tenant_id: scenario === 'mismatched-tenant' ? 'another-tenant' : tenantId,
      created_at: new Date(),
    });
    if (scenario === 'missing-tenant' || scenario === 'foreign-tenant') {
      assert.equal((await read(owner, `OwnerTenantPhoneIndexes/${owner.uid}/phones/${phoneHash}`)).status, 200);
      assert.equal((await read(owner, `Tenants/${tenantId}`)).status, 403);
    }
    if (scenario === 'foreign-index') {
      assert.equal((await read(owner, `OwnerTenantPhoneIndexes/${other.uid}/phones/${phoneHash}`)).status, 403);
    }
    const contractId = `contract-${scenario}`;
    assert.equal((await commit(owner, writes(owner.uid, 'owned', roomId, tenantId, contractId, false))).status, 403);
    assert.equal((await db.doc(`Contracts/${contractId}`).get()).exists, false);
    assert.equal((await db.doc(`Rooms/${roomId}`).get()).get('room_status'), 'AVAILABLE');
    assert.equal((await db.doc(`ContractRoomLocks/${roomId}`).get()).get('contract_id'), null);
  });
}

test('legacy tenant without owner cannot be linked or modified by an owner', async () => {
  const ref = db.doc('Tenants/legacy-unowned');
  const before = (await ref.get()).data();
  assert.equal((await commit(owner, writes(owner.uid, 'owned', 'blocked', 'legacy-unowned', 'legacy-use', false))).status, 403);
  assert.equal((await commit(owner, [update('Tenants/legacy-unowned', { owner_id: str(owner.uid) })])).status, 403);
  assert.deepEqual((await ref.get()).data(), before);
  assert.equal((await db.doc('Contracts/legacy-use').get()).exists, false);
  assert.equal((await db.doc('Rooms/blocked').get()).get('room_status'), 'AVAILABLE');
});

test('unreviewed and previously active rooms cannot acquire new contracts or untrusted locks', async () => {
  assert.equal((await commit(owner, writes(owner.uid, 'owned', 'unreviewed', 'person1', 'unreviewed-contract', false))).status, 403);
  assert.equal((await commit(owner, [create('ContractRoomLocks/unreviewed', {
    owner_id: str(owner.uid), property_id: str('owned'), room_id: str('unreviewed'),
    contract_id: { nullValue: null },
  }, ['updated_at'])])).status, 403);
  assert.equal((await commit(owner, writes(owner.uid, 'owned', 'legacy', 'person1', 'duplicate', false))).status, 403);
  assert.equal((await commit(owner, [update('Rooms/room1', { room_status: str('AVAILABLE') })])).status, 403);
});

test('new tenant or index cannot be created without the linked contract', async () => {
  const otherHash = 'b'.repeat(64);
  const fields = tenantFields(owner.uid, 'orphan', 'nonexistent');
  fields.phone_index_hash = str(otherHash);
  const orphan = create('Tenants/orphan', fields, ['created_at', 'updated_at']);
  const index = create(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${otherHash}`,
    { tenant_id: str('orphan') }, ['created_at']);
  assert.equal((await commit(owner, [orphan, index])).status, 403);
  assert.equal((await db.doc('Tenants/orphan').get()).exists, false);
});

test('new room and its empty lock can only be created together', async () => {
  const room = create('Rooms/new-room', {
    property_id: str('owned'), room_number: str('new'), area: int(20),
    base_rent: int(3000000), room_status: str('AVAILABLE'), note: str(''),
    floor: int(1), room_type: str('Studio'),
  }, ['created_at', 'updated_at']);
  const lock = create('ContractRoomLocks/new-room', {
    owner_id: str(owner.uid), property_id: str('owned'), room_id: str('new-room'),
    contract_id: { nullValue: null },
  }, ['updated_at']);
  assert.equal((await commit(owner, [room])).status, 403);
  assert.equal((await db.doc('Rooms/new-room').get()).exists, false);
  assert.equal((await commit(owner, [lock])).status, 403);
  assert.equal((await db.doc('ContractRoomLocks/new-room').get()).exists, false);
  const invalidLock = create('ContractRoomLocks/new-room', {
    owner_id: str(other.uid), property_id: str('owned'), room_id: str('new-room'),
    contract_id: { nullValue: null },
  }, ['updated_at']);
  assert.equal((await commit(owner, [room, invalidLock])).status, 403);
  assert.equal((await db.doc('Rooms/new-room').get()).exists, false);
  assert.equal((await db.doc('ContractRoomLocks/new-room').get()).exists, false);
  assert.equal((await commit(owner, [room, lock])).status, 200);
  assert.equal((await db.doc('Rooms/new-room').get()).get('floor'), 1);
  assert.equal((await db.doc('Rooms/new-room').get()).get('room_type'), 'Studio');
  assert.equal((await commit(owner, [update('Rooms/new-room', {
    floor: int(2), room_type: str('Legacy type'),
  })])).status, 200);
  assert.equal((await commit(owner, writes(owner.uid, 'owned', 'new-room', 'person1', 'new-contract', false))).status, 200);
});

test('archived Tenant profiles cannot be reused for a new contract', async () => {
  const tenantId = 'archived-tenant-profile';
  const roomId = 'archived-tenant-room';
  const contractId = 'archived-tenant-contract';
  const archivedHash = createHash('sha256').update('0900000000').digest('hex');
  await db.doc(`Tenants/${tenantId}`).set({
    tenant_id: tenantId, owner_id: owner.uid, user_id: null,
    full_name: 'Archived Tenant', phone_number: '0900000000',
    phone_index_hash: archivedHash, profile_status: 'ARCHIVED', identity_info: {},
  });
  await db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${archivedHash}`).set({ tenant_id: tenantId });
  await db.doc(`Rooms/${roomId}`).set({
    property_id: 'owned', room_number: roomId, area: 20, base_rent: 3000000,
    room_status: 'AVAILABLE', note: '',
  });
  await db.doc(`ContractRoomLocks/${roomId}`).set({
    owner_id: owner.uid, property_id: 'owned', room_id: roomId,
    contract_id: null, updated_at: new Date(),
  });
  assert.equal((await commit(owner, writes(owner.uid, 'owned', roomId, tenantId, contractId, false))).status, 403);
  assert.equal((await db.doc(`Contracts/${contractId}`).get()).exists, false);
  assert.equal((await db.doc(`Tenants/${tenantId}`).get()).get('profile_status'), 'ARCHIVED');
});
