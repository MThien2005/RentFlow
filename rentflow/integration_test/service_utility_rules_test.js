'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const requireFunctions = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = requireFunctions('firebase-admin/app');
const { getAuth } = requireFunctions('firebase-admin/auth');
const { getFirestore } = requireFunctions('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the dedicated service/rates emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const str = value => ({ stringValue: value });
const integer = value => ({ integerValue: String(value) });
const nil = { nullValue: null };
const timestamp = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });
const name = path => `${root}/${path}`;
const headers = user => ({
  'Content-Type': 'application/json',
  ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
});
const read = (user, path) => fetch(`${url}/${path}`, { headers: headers(user) });
const query = (user, collection, field, value) => fetch(`${url}:runQuery`, {
  method: 'POST',
  headers: headers(user),
  body: JSON.stringify({
    structuredQuery: {
      from: [{ collectionId: collection }],
      where: {
        fieldFilter: {
          field: { fieldPath: field },
          op: 'EQUAL',
          value: str(value),
        },
      },
    },
  }),
});
const commit = (user, writes) => fetch(`${url}:commit`, {
  method: 'POST',
  headers: headers(user),
  body: JSON.stringify({ writes }),
});
function create(path, fields, transforms = []) {
  return {
    update: { name: name(path), fields },
    currentDocument: { exists: false },
    ...(transforms.length ? { updateTransforms: transforms } : {}),
  };
}
function update(path, fields, transforms = []) {
  return {
    update: { name: name(path), fields },
    updateMask: { fieldPaths: Object.keys(fields) },
    currentDocument: { exists: true },
    ...(transforms.length ? { updateTransforms: transforms } : {}),
  };
}
async function account(email, role = 'OWNER') {
  const password = 'Test-only-password-42!';
  const record = await auth.createUser({ email, password, emailVerified: true });
  await db.doc(`Users/${record.uid}`).set({
    user_id: record.uid,
    firebase_uid: record.uid,
    email,
    full_name: 'Service Emulator Owner',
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

let owner;
let other;
let tenant;
let manager;
before(async () => {
  owner = await account('service-owner@example.invalid');
  other = await account('service-other@example.invalid');
  tenant = await account('service-tenant@example.invalid', 'TENANT');
  manager = await account('service-manager@example.invalid', 'MANAGER');
  await db.doc('Properties/service-home').set({
    owner_id: owner.uid,
    property_name: 'Service Home',
    address: 'Emulator',
    property_status: 'ACTIVE',
  });
  await db.doc('Properties/service-other-home').set({
    owner_id: other.uid,
    property_name: 'Other Home',
    address: 'Emulator',
    property_status: 'ACTIVE',
  });
  await db.doc('Rooms/service-room').set({
    property_id: 'service-home',
    room_number: 'A01',
    area: 30,
    base_rent: 1000000,
    room_status: 'AVAILABLE',
    note: '',
  });
  await db.doc('Rooms/service-room-two').set({
    property_id: 'service-home',
    room_number: 'A02',
    area: 30,
    base_rent: 1000000,
    room_status: 'AVAILABLE',
    note: '',
  });
  await db.doc('Rooms/service-other-room').set({
    property_id: 'service-other-home',
    room_number: 'B01',
    area: 30,
    base_rent: 1000000,
    room_status: 'AVAILABLE',
    note: '',
  });
  await db.doc('Services/service-existing').set({
    owner_id: owner.uid,
    created_by: owner.uid,
    service_name: 'Internet',
    description: 'Monthly network fee',
    pricing_type: 'FIXED',
    price: 100000,
    unit: 'tháng',
    service_status: 'ACTIVE',
    scope_type: 'SELECTED_ROOMS',
    property_ids: [],
    room_ids: ['service-room'],
  });
  await db.doc('UtilityRates/electric-current').set({
    property_id: 'service-home',
    utility_type: 'ELECTRICITY',
    unit: 'kWh',
    unit_price: 3500,
    effective_from: new Date('2026-01-01T00:00:00Z'),
    effective_to: null,
    created_by: owner.uid,
  });
  await db.doc('UtilityRates/water-current').set({
    property_id: 'service-home',
    utility_type: 'WATER',
    unit: 'm³',
    unit_price: 12000,
    effective_from: new Date('2026-01-01T00:00:00Z'),
    effective_to: null,
    created_by: owner.uid,
  });
  await db.doc('Properties/service-home/UtilityRateLocks/ELECTRICITY').set({
    owner_id: owner.uid,
    property_id: 'service-home',
    utility_type: 'ELECTRICITY',
    current_rate_id: 'electric-current',
    previous_rate_id: null,
  });
});
after(async () => deleteApp(app));

test('Owner creates and updates only their own Services', async () => {
  const serviceFields = {
    owner_id: str(owner.uid),
    created_by: str(owner.uid),
    service_name: str('Vệ sinh'),
    description: str('Khu vực chung'),
    pricing_type: str('FIXED'),
    price: integer(30000),
    unit: str('tháng'),
    service_status: str('ACTIVE'),
    scope_type: str('SELECTED_ROOMS'),
    property_ids: { arrayValue: { values: [] } },
    room_ids: { arrayValue: { values: [str('service-room')] } },
  };
  assert.equal((await commit(owner, [
    create('Services/service-created', serviceFields, [
      timestamp('created_at'), timestamp('updated_at'),
    ]),
  ])).status, 200);
  assert.equal((await read(owner, 'Services/service-created')).status, 200);
  assert.equal((await query(owner, 'Services', 'owner_id', owner.uid)).status, 200);
  assert.equal((await query(other, 'Services', 'owner_id', other.uid)).status, 200);
  assert.equal((await read(other, 'Services/service-created')).status, 403);
  assert.equal((await read(tenant, 'Services/service-created')).status, 403);
  assert.equal((await read(manager, 'Services/service-created')).status, 403);
  const tenantService = {
    ...serviceFields,
    owner_id: str(tenant.uid),
    created_by: str(tenant.uid),
  };
  assert.equal((await commit(tenant, [
    create('Services/tenant-created', tenantService, [
      timestamp('created_at'), timestamp('updated_at'),
    ]),
  ])).status, 403);
  assert.equal((await commit(tenant, [
    update('Services/service-existing', { description: str('Tenant edit') }, [
      timestamp('updated_at'),
    ]),
  ])).status, 403);
  assert.equal((await commit(other, [
    update('Services/service-existing', { price: integer(1) }, [
      timestamp('updated_at'),
    ]),
  ])).status, 403);
  assert.equal((await commit(owner, [
    update('Services/service-existing', {
      description: str('Updated'), updated_by: str(owner.uid),
    }, [
      timestamp('updated_at'),
    ]),
  ])).status, 200);
  assert.equal((await commit(owner, [
    update('Services/service-existing', { owner_id: str(other.uid) }, [
      timestamp('updated_at'),
    ]),
  ])).status, 403);
  assert.equal((await commit(owner, [{
    delete: name('Services/service-existing'),
  }])).status, 403);
});

test('Owner can atomically update a service and rotate multi-room applications', async () => {
  const servicePath = 'Services/service-atomic-owner';
  const serviceData = {
    owner_id: str(owner.uid),
    created_by: str(owner.uid),
    service_name: str('Shared cleaning'),
    description: str(''),
    pricing_type: str('FIXED'),
    price: integer(30000),
    unit: str('tháng'),
    service_status: str('ACTIVE'),
    scope_type: str('SELECTED_PROPERTIES'),
    property_ids: { arrayValue: { values: [str('service-home')] } },
    room_ids: { arrayValue: { values: [] } },
  };
  const application = (roomId, price, effectiveTo = nil) => ({
    service_id: str('service-atomic-owner'),
    property_id: str('service-home'),
    room_id: str(roomId),
    price: integer(price),
    effective_from: nil,
    effective_to: effectiveTo,
  });
  const initial = await commit(owner, [
    create(servicePath, serviceData, [timestamp('created_at'), timestamp('updated_at')]),
    create('AppliedServices/atomic-old-one', application('service-room', 30000),
      [timestamp('effective_from')]),
    create('AppliedServices/atomic-old-two', application('service-room-two', 30000),
      [timestamp('effective_from')]),
  ]);
  assert.equal(initial.status, 200, await initial.text());

  const rotated = await commit(owner, [
    update(servicePath, {
      price: integer(35000), updated_by: str(owner.uid),
    }, [timestamp('updated_at')]),
    update('AppliedServices/atomic-old-one', { effective_to: nil },
      [timestamp('effective_to')]),
    update('AppliedServices/atomic-old-two', { effective_to: nil },
      [timestamp('effective_to')]),
    create('AppliedServices/atomic-new-one', application('service-room', 35000),
      [timestamp('effective_from')]),
    create('AppliedServices/atomic-new-two', application('service-room-two', 35000),
      [timestamp('effective_from')]),
  ]);
  assert.equal(rotated.status, 200, await rotated.text());
});

test('a denied cross-Owner application leaves no Service or AppliedService behind', async () => {
  const service = {
    owner_id: str(owner.uid),
    created_by: str(owner.uid),
    service_name: str('Phí thử nghiệm'),
    description: str(''),
    pricing_type: str('FIXED'),
    price: integer(30000),
    unit: str('tháng'),
    service_status: str('ACTIVE'),
    scope_type: str('SELECTED_ROOMS'),
    property_ids: { arrayValue: { values: [] } },
    room_ids: { arrayValue: { values: [str('service-room')] } },
  };
  const application = {
    service_id: str('service-atomic-failure'),
    property_id: str('service-other-home'),
    room_id: str('service-other-room'),
    price: integer(30000),
    effective_from: nil,
    effective_to: nil,
  };
  assert.equal((await commit(owner, [
    create('Services/service-atomic-failure', service, [
      timestamp('created_at'),
      timestamp('updated_at'),
    ]),
    create('AppliedServices/service-atomic-failure-app', application, [
      timestamp('effective_from'),
    ]),
  ])).status, 403);
  assert.equal(
    (await db.doc('Services/service-atomic-failure').get()).exists,
    false,
  );
  assert.equal(
    (await db.doc('AppliedServices/service-atomic-failure-app').get()).exists,
    false,
  );
});

test('AppliedServices are property-scoped and preserve the price history', async () => {
  const application = {
    service_id: str('service-existing'),
    property_id: str('service-home'),
    room_id: str('service-room'),
    price: integer(100000),
    effective_from: nil,
    effective_to: nil,
  };
  assert.equal((await commit(owner, [
    update('Services/service-existing', { updated_by: str(owner.uid) }, [
      timestamp('updated_at'),
    ]),
    create('AppliedServices/service-room-internet', application, [
      timestamp('effective_from'),
    ]),
  ])).status, 200);
  assert.equal((await query(
    owner,
    'AppliedServices',
    'service_id',
    'service-existing',
  )).status, 200);
  assert.equal((await query(
    other,
    'AppliedServices',
    'service_id',
    'service-existing',
  )).status, 403);
  assert.equal((await commit(other, [
    update('AppliedServices/service-room-internet', {
      effective_to: nil,
    }, [timestamp('effective_to')]),
  ])).status, 403);
  assert.equal((await commit(owner, [
    update('Services/service-existing', { updated_by: str(owner.uid) }, [
      timestamp('updated_at'),
    ]),
    update('AppliedServices/service-room-internet', {
      effective_to: nil,
    }, [timestamp('effective_to')]),
  ])).status, 200);
  assert.equal((await commit(owner, [
    update('AppliedServices/service-room-internet', {
      price: integer(1),
    }),
  ])).status, 403);
  assert.equal((await commit(owner, [
    create('AppliedServices/foreign-room-link', {
      ...application,
      room_id: str('service-other-room'),
      property_id: str('service-other-home'),
    }, [timestamp('effective_from')]),
  ])).status, 403);
});

test('new rooms only receive services in the Owner-selected property scope', async () => {
  await db.doc('Services/service-property-scope').set({
    owner_id: owner.uid,
    created_by: owner.uid,
    service_name: 'Vệ sinh',
    description: '',
    pricing_type: 'FIXED',
    price: 25000,
    unit: 'tháng',
    service_status: 'ACTIVE',
    scope_type: 'SELECTED_PROPERTIES',
    property_ids: ['service-home'],
    room_ids: [],
  });
  await db.doc('Rooms/service-room-added-later').set({
    property_id: 'service-home',
    room_number: 'A02',
    area: 30,
    base_rent: 1000000,
    room_status: 'AVAILABLE',
    note: '',
  });
  const application = {
    service_id: str('service-property-scope'),
    property_id: str('service-home'),
    room_id: str('service-room-added-later'),
    price: integer(25000),
    effective_from: nil,
    effective_to: nil,
  };
  assert.equal((await commit(owner, [
    update('Services/service-property-scope', {
      service_status: str('ACTIVE'), updated_by: str(owner.uid),
    }, [timestamp('updated_at')]),
    create('AppliedServices/service-added-room', application, [
      timestamp('effective_from'),
    ]),
  ])).status, 200);

  assert.equal((await commit(owner, [
    update('Services/service-property-scope', {
      service_status: str('ACTIVE'), updated_by: str(owner.uid),
    }, [timestamp('updated_at')]),
    create('AppliedServices/foreign-added-room', {
      ...application,
      property_id: str('service-other-home'),
      room_id: str('service-other-room'),
    }, [timestamp('effective_from')]),
  ])).status, 403);
  assert.equal(
    (await db.doc('AppliedServices/foreign-added-room').get()).exists,
    false,
  );
});

test('utility rate change closes the old period and advances its property lock atomically', async () => {
  const writes = [
    update('UtilityRates/electric-current', { effective_to: nil }, [
      timestamp('effective_to'),
    ]),
    create('UtilityRates/electric-next', {
      property_id: str('service-home'),
      utility_type: str('ELECTRICITY'),
      unit: str('kWh'),
      unit_price: integer(4000),
      effective_from: nil,
      effective_to: nil,
      created_by: str(owner.uid),
    }, [timestamp('effective_from')]),
    update('Properties/service-home/UtilityRateLocks/ELECTRICITY', {
      current_rate_id: str('electric-next'),
      previous_rate_id: str('electric-current'),
    }, [timestamp('updated_at')]),
  ];
  assert.equal((await commit(owner, writes)).status, 200);
  assert.equal((await query(
    owner,
    'UtilityRates',
    'property_id',
    'service-home',
  )).status, 200);
  assert.equal((await query(
    other,
    'UtilityRates',
    'property_id',
    'service-other-home',
  )).status, 200);
  assert.equal((await read(other, 'UtilityRates/electric-next')).status, 403);
  assert.equal((await read(tenant, 'UtilityRates/electric-next')).status, 403);
  assert.equal((await read(manager, 'UtilityRates/electric-next')).status, 403);
  assert.equal((await commit(owner, [
    update('UtilityRates/electric-next', { unit_price: integer(1) }),
  ])).status, 403);
  const missingLock = await commit(owner, [
    create('UtilityRates/without-lock', {
      property_id: str('service-home'),
      utility_type: str('WATER'),
      unit: str('m³'),
      unit_price: integer(12000),
      effective_from: nil,
      effective_to: nil,
      created_by: str(owner.uid),
    }, [timestamp('effective_from')]),
  ]);
  assert.equal(missingLock.status, 403);
  assert.equal((await db.doc('UtilityRates/without-lock').get()).exists, false);
  assert.equal((await commit(owner, [
    create('Properties/service-home/UtilityRateLocks/WATER', {
      owner_id: str(owner.uid),
      property_id: str('service-home'),
      utility_type: str('WATER'),
      current_rate_id: str('rate-without-document'),
      previous_rate_id: nil,
    }, [timestamp('updated_at')]),
  ])).status, 403);

  const competing = id => commit(owner, [
    update('UtilityRates/electric-next', { effective_to: nil }, [
      timestamp('effective_to'),
    ]),
    create(`UtilityRates/${id}`, {
      property_id: str('service-home'),
      utility_type: str('ELECTRICITY'),
      unit: str('kWh'),
      unit_price: integer(id === 'electric-race-a' ? 4100 : 4200),
      effective_from: nil,
      effective_to: nil,
      created_by: str(owner.uid),
    }, [timestamp('effective_from')]),
    update('Properties/service-home/UtilityRateLocks/ELECTRICITY', {
      current_rate_id: str(id),
      previous_rate_id: str('electric-next'),
    }, [timestamp('updated_at')]),
  ]);
  const raceResults = await Promise.all([
    competing('electric-race-a'),
    competing('electric-race-b'),
  ]);
  assert.equal(raceResults.filter(result => result.status === 200).length, 1);
  assert.equal(
    Number((await db.doc('UtilityRates/electric-race-a').get()).exists) +
      Number((await db.doc('UtilityRates/electric-race-b').get()).exists),
    1,
  );
  const oldRate = (await db.doc('UtilityRates/electric-current').get()).data();
  assert.equal(oldRate.unit_price, 3500);
  assert.equal(typeof oldRate.effective_to.toDate, 'function');
});

test('first update of an existing legacy rate initializes its lock in the same commit', async () => {
  const writes = [
    update('UtilityRates/water-current', { effective_to: nil }, [
      timestamp('effective_to'),
    ]),
    create('UtilityRates/water-next', {
      property_id: str('service-home'),
      utility_type: str('WATER'),
      unit: str('m³'),
      unit_price: integer(14000),
      effective_from: nil,
      effective_to: nil,
      created_by: str(owner.uid),
    }, [timestamp('effective_from')]),
    create('Properties/service-home/UtilityRateLocks/WATER', {
      owner_id: str(owner.uid),
      property_id: str('service-home'),
      utility_type: str('WATER'),
      current_rate_id: str('water-next'),
      previous_rate_id: str('water-current'),
    }, [timestamp('updated_at')]),
  ];
  assert.equal((await commit(owner, writes)).status, 200);
  assert.equal(
    (await db.doc('Properties/service-home/UtilityRateLocks/WATER').get())
      .data().current_rate_id,
    'water-next',
  );
});
