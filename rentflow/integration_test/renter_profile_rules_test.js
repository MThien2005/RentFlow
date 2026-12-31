'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const { createHash } = require('node:crypto');
const requireFunctions = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = requireFunctions('firebase-admin/app');
const { getAuth } = requireFunctions('firebase-admin/auth');
const { getFirestore } = requireFunctions('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the isolated renter-profile emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const str = value => ({ stringValue: value });
const name = path => `${root}/${path}`;
const hash = phone => createHash('sha256').update(phone).digest('hex');
const headers = user => ({
  'Content-Type': 'application/json',
  ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
});
const read = (user, path) => fetch(`${url}/${path}`, { headers: headers(user) });
const query = (user, collection, field, value) => fetch(`${url}:runQuery`, {
  method: 'POST',
  headers: headers(user),
  body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: collection }],
    where: { fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: str(value) } },
  } }),
});
const commit = (user, writes) => fetch(`${url}:commit`, {
  method: 'POST',
  headers: headers(user),
  body: JSON.stringify({ writes }),
});
const transform = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });

async function account(email, role = 'OWNER') {
  const password = 'Test-only-password-42!';
  const record = await auth.createUser({ email, password, emailVerified: true });
  await db.doc(`Users/${record.uid}`).set({
    user_id: record.uid,
    firebase_uid: record.uid,
    email,
    full_name: 'Emulator User',
    phone_number: '',
    role,
    account_status: 'ACTIVE',
  });
  await db.doc(`AuthUidMappings/${record.uid}`).set({
    user_document_id: record.uid,
    user_id: record.uid,
  });
  const response = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  assert.equal(response.status, 200);
  return { uid: record.uid, token: (await response.json()).idToken };
}

function profileUpdate(owner, tenantId, phone, identityInfo, nameValue = 'Updated Name') {
  return {
    update: {
      name: name(`Tenants/${tenantId}`),
      fields: {
        full_name: str(nameValue),
        phone_number: str(phone),
        phone_index_hash: str(hash(phone)),
        email: str('updated@example.invalid'),
        identity_info: { mapValue: { fields: identityInfo } },
      },
    },
    updateMask: {
      fieldPaths: [
        'full_name', 'phone_number', 'phone_index_hash', 'email', 'identity_info',
      ],
    },
    currentDocument: { exists: true },
    updateTransforms: [transform('updated_at')],
  };
}

function createIndex(ownerId, tenantId, phone) {
  return {
    update: {
      name: name(`OwnerTenantPhoneIndexes/${ownerId}/phones/${hash(phone)}`),
      fields: { tenant_id: str(tenantId) },
    },
    currentDocument: { exists: false },
    updateTransforms: [transform('created_at')],
  };
}

let owner;
let other;
let linkedTenant;
let tenantId = 'owned-profile';
const oldPhone = '0901234567';
const newPhone = '0907654321';
const dateOfBirth = '1994-04-03T00:00:00.000Z';

before(async () => {
  owner = await account('renter-profile-owner@example.invalid');
  other = await account('renter-profile-other@example.invalid');
  linkedTenant = await account('renter-profile-linked@example.invalid', 'TENANT');
  for (const [id, user] of [['owned-profile', owner], ['foreign-profile', other]]) {
    const phone = id === 'owned-profile' ? oldPhone : '0908888888';
    await db.doc(`Tenants/${id}`).set({
      tenant_id: id,
      owner_id: user.uid,
      user_id: id === 'owned-profile' ? linkedTenant.uid : null,
      full_name: 'Original Name',
      phone_number: phone,
      phone_index_hash: hash(phone),
      created_for_contract_id: 'contract-existing',
      email: '',
      identity_info: {},
      link_status: id === 'owned-profile' ? 'LINKED' : 'UNLINKED',
      linked_at: id === 'owned-profile' ? new Date() : null,
      linked_by: id === 'owned-profile' ? owner.uid : null,
      created_at: new Date(),
      updated_at: new Date(),
    });
    await db.doc(`OwnerTenantPhoneIndexes/${user.uid}/phones/${hash(phone)}`).set({
      tenant_id: id,
      created_at: new Date(),
    });
  }
});

after(async () => deleteApp(app));

test('Owner updates personal profile and rotates its phone index atomically', async () => {
  const identity = {
    date_of_birth: { timestampValue: dateOfBirth },
    gender: str('FEMALE'),
    cccd: str('012345678901'),
    hometown: str('Da Nang'),
  };
  const writes = [
    profileUpdate(owner, tenantId, newPhone, identity),
    createIndex(owner.uid, tenantId, newPhone),
    { delete: name(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash(oldPhone)}`) },
  ];
  const response = await commit(owner, writes);
  assert.equal(response.status, 200, await response.text());

  const profile = (await db.doc(`Tenants/${tenantId}`).get()).data();
  assert.equal(profile.full_name, 'Updated Name');
  assert.equal(profile.phone_number, newPhone);
  assert.equal(profile.phone_index_hash, hash(newPhone));
  assert.equal(profile.email, 'updated@example.invalid');
  assert.equal(
    profile.identity_info.date_of_birth.toDate().toISOString(),
    dateOfBirth,
  );
  assert.equal(profile.identity_info.gender, 'FEMALE');
  assert.equal(profile.identity_info.cccd, '012345678901');
  assert.equal(profile.identity_info.hometown, 'Da Nang');
  assert.equal(profile.user_id, linkedTenant.uid);
  assert.equal(profile.link_status, 'LINKED');
  assert.equal(typeof profile.linked_at.toDate, 'function');
  assert.equal(profile.linked_by, owner.uid);
  assert.equal(profile.created_for_contract_id, 'contract-existing');
  assert.equal((await db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash(newPhone)}`).get()).get('tenant_id'), tenantId);
  assert.equal((await db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash(oldPhone)}`).get()).exists, false);
});

test('profile update preserves existing identity keys and enforces Owner scope', async () => {
  const customDate = new Date('2020-01-02T03:04:05.000Z');
  await db.doc(`Tenants/${tenantId}`).update({
    identity_info: { hometown: 'Existing', custom_verified_at: customDate },
  });
  const response = await commit(owner, [
    profileUpdate(owner, tenantId, newPhone, {
      hometown: str('Existing'),
      gender: str('MALE'),
      cccd: str('111111111111'),
      custom_verified_at: {
        timestampValue: customDate.toISOString(),
      },
    }),
  ]);
  assert.equal(response.status, 200, await response.text());
  const profile = (await db.doc(`Tenants/${tenantId}`).get()).data();
  assert.equal(profile.identity_info.hometown, 'Existing');
  assert.equal(
    profile.identity_info.custom_verified_at.toDate().toISOString(),
    customDate.toISOString(),
  );
  assert.equal(profile.identity_info.gender, 'MALE');

  assert.equal((await read(other, `Tenants/${tenantId}`)).status, 403);
  assert.equal((await query(other, 'Tenants', 'owner_id', owner.uid)).status, 403);
  assert.equal((await commit(other, [
    profileUpdate(other, tenantId, newPhone, {}),
  ])).status, 403);
});

test('phone index changes and linkage metadata cannot be partially changed', async () => {
  const changedWithoutIndexes = await commit(owner, [
    profileUpdate(owner, tenantId, oldPhone, {}),
  ]);
  assert.equal(changedWithoutIndexes.status, 403);

  const linkMutation = profileUpdate(owner, tenantId, oldPhone, {});
  linkMutation.update.fields.user_id = str('some-user');
  linkMutation.update.fields.link_status = str('LINKED');
  linkMutation.updateMask.fieldPaths.push('user_id', 'link_status');
  assert.equal((await commit(owner, [linkMutation])).status, 403);
});

test('colliding phone index cannot be claimed by another tenant', async () => {
  const conflictPhone = '0909999999';
  await db.doc('Tenants/another-owned-profile').set({
    tenant_id: 'another-owned-profile',
    owner_id: owner.uid,
    user_id: null,
    full_name: 'Other Owned',
    phone_number: conflictPhone,
    phone_index_hash: hash(conflictPhone),
    created_for_contract_id: 'other-contract',
    email: '',
    identity_info: {},
    link_status: 'UNLINKED',
    linked_at: null,
    linked_by: null,
    created_at: new Date(),
    updated_at: new Date(),
  });
  await db.doc(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash(conflictPhone)}`).set({
    tenant_id: 'another-owned-profile',
    created_at: new Date(),
  });
  const writes = [
    profileUpdate(owner, tenantId, conflictPhone, {}),
    createIndex(owner.uid, tenantId, conflictPhone),
    { delete: name(`OwnerTenantPhoneIndexes/${owner.uid}/phones/${hash(newPhone)}`) },
  ];
  assert.equal((await commit(owner, writes)).status, 403);
  const profile = (await db.doc(`Tenants/${tenantId}`).get()).data();
  assert.equal(profile.phone_number, newPhone);
  assert.equal((await read(owner, `Tenants/foreign-profile`)).status, 403);
});
