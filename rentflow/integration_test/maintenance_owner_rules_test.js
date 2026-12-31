'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const requireFunctions = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = requireFunctions('firebase-admin/app');
const { getAuth } = requireFunctions('firebase-admin/auth');
const { getFirestore } = requireFunctions('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    !['demo-rentflow-maintenance', 'demo-rentflow'].includes(projectId)) {
  throw new Error('Tests require an explicitly configured Auth and Firestore Emulator project.');
}

const app = initializeApp({ projectId });
const auth = getAuth(app);
const db = getFirestore(app);
const root = `projects/${projectId}/databases/(default)/documents`;
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const str = value => ({ stringValue: value });
const stamp = value => ({ timestampValue: value.toISOString() });
const requestTime = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });
const name = path => `${root}/${path}`;
const headers = user => ({
  'Content-Type': 'application/json',
  ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
});
const read = (user, path) => fetch(`${url}/${path}`, { headers: headers(user) });
const commit = (user, writes) => fetch(`${url}:commit`, {
  method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
});
const queryProperty = (user, propertyId) => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user),
  body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: 'MaintenanceRequests' }],
    where: { fieldFilter: {
      field: { fieldPath: 'property_id' }, op: 'EQUAL', value: str(propertyId),
    } },
  } }),
});
const queryAll = user => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user),
  body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: 'MaintenanceRequests' }],
  } }),
});

function create(path, fields) {
  return {
    update: { name: name(path), fields: encodeFields(fields) },
    currentDocument: { exists: false },
  };
}

function encodeValue(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === 'string') return str(value);
  if (typeof value === 'boolean') return { booleanValue: value };
  if (typeof value === 'number') {
    return Number.isInteger(value)
      ? { integerValue: String(value) }
      : { doubleValue: value };
  }
  if (value instanceof Date) return stamp(value);
  if (Array.isArray(value)) return { arrayValue: { values: value.map(encodeValue) } };
  if (typeof value === 'object') {
    return { mapValue: { fields: encodeFields(value) } };
  }
  throw new TypeError(`Unsupported Firestore fixture value: ${typeof value}`);
}

function encodeFields(fields) {
  return Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, encodeValue(value)]));
}

function update(path, fields, transforms = []) {
  return {
    update: { name: name(path), fields },
    updateMask: { fieldPaths: Object.keys(fields) },
    currentDocument: { exists: true },
    ...(transforms.length ? { updateTransforms: transforms } : {}),
  };
}

function repairFields(propertyId, roomId, tenantId, status = 'PENDING') {
  return {
    request_id: 'maintenance-valid',
    property_id: propertyId,
    room_id: roomId,
    tenant_id: tenantId,
    title: 'Rò rỉ vòi nước',
    description: 'Vòi nước bị rò rỉ.',
    request_status: status,
    created_at: new Date('2026-12-01T10:00:00.000Z'),
    completed_at: null,
    resolution_note: '',
    image_url: '',
    manager_id: '',
  };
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

let owner, other, tenant, manager, unverified, disabled;
before(async () => {
  owner = await account('maintenance-owner@example.invalid');
  other = await account('maintenance-other@example.invalid');
  tenant = await account('maintenance-tenant@example.invalid', 'TENANT');
  manager = await account('maintenance-manager@example.invalid', 'MANAGER');
  unverified = await account('maintenance-unverified@example.invalid', 'OWNER', false);
  disabled = await account('maintenance-disabled@example.invalid', 'OWNER', true, 'DISABLED');

  for (const [id, uid] of [
    ['maintenance-home', owner.uid],
    ['maintenance-other-home', other.uid],
  ]) {
    await db.doc(`Properties/${id}`).set({
      owner_id: uid, property_name: 'Nhà Emulator', address: 'Emulator',
      property_status: 'ACTIVE',
    });
  }
  await db.doc('Rooms/maintenance-room').set({
    property_id: 'maintenance-home', room_number: 'A01', area: 30,
    base_rent: 1000000, room_status: 'OCCUPIED', note: '',
  });
  await db.doc('Tenants/maintenance-tenant-profile').set({
    tenant_id: 'tenant-business-id', owner_id: owner.uid,
    user_id: tenant.uid, full_name: 'Tenant Emulator',
  });
  await db.doc('MaintenanceRequests/maintenance-valid').set(
    repairFields('maintenance-home', 'maintenance-room', 'tenant-business-id'),
  );
  await db.doc('MaintenanceRequests/maintenance-second').set({
    ...repairFields('maintenance-home', 'maintenance-room', 'tenant-business-id'),
    request_id: 'maintenance-second',
  });
  await db.doc('MaintenanceRequests/maintenance-other').set({
    ...repairFields(
      'maintenance-other-home',
      'maintenance-other-room',
      'other-tenant',
    ),
    request_id: 'maintenance-other',
  });
  await db.doc('MaintenanceRequests/maintenance-reject').set({
    ...repairFields('maintenance-home', 'maintenance-room', 'tenant-business-id'),
    request_id: 'maintenance-reject',
  });
  await db.doc('MaintenanceRequests/maintenance-complete').set({
    ...repairFields(
      'maintenance-home',
      'maintenance-room',
      'tenant-business-id',
      'PROCESSING',
    ),
    request_id: 'maintenance-complete',
  });
});

after(async () => deleteApp(app));

test('owner reads only requests scoped to an owned property', async () => {
  assert.equal((await read(owner, `Users/${owner.uid}`)).status, 200);
  assert.equal((await read(owner, 'Properties/maintenance-home')).status, 200);
  const request = await read(owner, 'MaintenanceRequests/maintenance-valid');
  assert.equal(request.status, 200, await request.text());
  const owned = await queryProperty(owner, 'maintenance-home');
  assert.equal(owned.status, 200);
  assert.equal((await owned.json()).filter(row => row.document).length, 4);
  assert.equal((await read(owner, 'MaintenanceRequests/maintenance-other')).status, 403);
  assert.equal((await queryProperty(owner, 'maintenance-other-home')).status, 403);
  assert.equal((await queryAll(owner)).status, 403);
});

test('owner can accept, complete, or reject only along the supported lifecycle', async () => {
  assert.equal((await commit(owner, [update('MaintenanceRequests/maintenance-valid', {
    request_status: str('PROCESSING'),
    resolution_note: str('Đang kiểm tra.'),
  }, [requestTime('updated_at')])])).status, 200);
  assert.equal((await commit(owner, [update('MaintenanceRequests/maintenance-valid', {
    request_status: str('COMPLETED'),
    resolution_note: str('Đã khắc phục.'),
  }, [requestTime('updated_at'), requestTime('completed_at')])])).status, 200);
  const completed = await read(owner, 'MaintenanceRequests/maintenance-valid');
  const completedData = await completed.json();
  assert.equal(completedData.fields.request_status.stringValue, 'COMPLETED');
  assert.ok(completedData.fields.completed_at.timestampValue);

  assert.equal((await commit(owner, [update('MaintenanceRequests/maintenance-reject', {
    request_status: str('REJECTED'),
    resolution_note: str('Từ chối theo xác nhận.'),
  }, [requestTime('updated_at')])])).status, 200);
  const rejected = await read(owner, 'MaintenanceRequests/maintenance-reject');
  assert.equal((await rejected.json()).fields.request_status.stringValue, 'REJECTED');
});

test('invalid state transitions and updates to identity or non-status fields are denied', async () => {
  assert.equal((await commit(owner, [update('MaintenanceRequests/maintenance-second', {
    request_status: str('COMPLETED'),
  }, [requestTime('completed_at')])])).status, 403);
  for (const [field, value] of [
    ['request_id', str('forged')],
    ['property_id', str('maintenance-other-home')],
    ['room_id', str('maintenance-other-room')],
    ['tenant_id', str('forged-tenant')],
    ['owner_id', str(owner.uid)],
    ['resolution_note', str('forged note')],
    ['manager_id', str('forged-manager')],
    ['title', str('forged title')],
  ]) {
    assert.equal(
      (await commit(owner, [update('MaintenanceRequests/maintenance-second', {
        [field]: value,
      })])).status,
      403,
      `Expected ${field} mutation to be denied`,
    );
  }
  assert.equal((await commit(owner, [{ delete: name('MaintenanceRequests/maintenance-second') }])).status, 403);
  assert.equal((await commit(owner, [create('MaintenanceRequests/forged',
    repairFields('maintenance-home', 'maintenance-room', 'tenant-business-id'))])).status, 403);
});

test('other owners, tenants, managers, unverified, disabled, and anonymous users cannot access requests', async () => {
  for (const user of [other, tenant, manager, unverified, disabled, null]) {
    assert.equal((await read(user, 'MaintenanceRequests/maintenance-valid')).status, 403);
    assert.equal((await queryProperty(user, 'maintenance-home')).status, 403);
    assert.equal((await commit(user, [update('MaintenanceRequests/maintenance-valid', {
      request_status: str('PROCESSING'),
    })])).status, 403);
  }
});

test('a completed or rejected request cannot be reopened or changed again', async () => {
  assert.equal((await commit(owner, [update('MaintenanceRequests/maintenance-complete', {
    request_status: str('PENDING'),
  })])).status, 403);
  const record = await read(owner, 'MaintenanceRequests/maintenance-complete');
  assert.equal((await record.json()).fields.request_status.stringValue, 'PROCESSING');
});
