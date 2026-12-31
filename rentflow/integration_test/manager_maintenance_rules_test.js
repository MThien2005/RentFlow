'use strict';

const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const { resolve } = require('node:path');
const functionsRequire = createRequire(resolve('functions/package.json'));
const { initializeApp, deleteApp } = functionsRequire('firebase-admin/app');
const { getAuth } = functionsRequire('firebase-admin/auth');
const { getFirestore } = functionsRequire('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the Manager Auth and Firestore emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const name = path => `${root}/${path}`;
const str = value => ({ stringValue: value });
const timestamp = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });
const encode = value => {
  if (value === null) return { nullValue: null };
  if (typeof value === 'string') return str(value);
  if (typeof value === 'boolean') return { booleanValue: value };
  if (typeof value === 'number') return { integerValue: String(value) };
  if (value instanceof Date) return { timestampValue: value.toISOString() };
  if (Array.isArray(value)) return { arrayValue: { values: value.map(encode) } };
  return { mapValue: { fields: encodeFields(value) } };
};
const encodeFields = fields => Object.fromEntries(
  Object.entries(fields).map(([key, value]) => [key, encode(value)]),
);
const headers = user => ({ 'Content-Type': 'application/json', ...(user ? { Authorization: `Bearer ${user.token}` } : {}) });
const read = (user, path) => fetch(`${url}/${path}`, { headers: headers(user) });
const queryProperty = (user, propertyId) => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user), body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: 'MaintenanceRequests' }],
    where: { fieldFilter: {
      field: { fieldPath: 'property_id' }, op: 'EQUAL', value: str(propertyId),
    } },
  } }),
});
const commit = (user, writes) => fetch(`${url}:commit`, {
  method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
});
const create = (path, data, times = []) => ({
  update: { name: name(path), fields: encodeFields(data) },
  currentDocument: { exists: false },
  ...(times.length ? { updateTransforms: times.map(timestamp) } : {}),
});
const update = (path, data, times = []) => ({
  update: { name: name(path), fields: encodeFields(data) },
  updateMask: { fieldPaths: Object.keys(data) },
  currentDocument: { exists: true },
  ...(times.length ? { updateTransforms: times.map(timestamp) } : {}),
});

async function account(email, role) {
  const password = 'Manager-maintenance-test-42!';
  const user = await auth.createUser({ email, password, emailVerified: true });
  await db.doc(`Users/${user.uid}`).set({
    user_id: user.uid, firebase_uid: user.uid, email, full_name: role,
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

after(async () => deleteApp(app));

test('Manager maintenance is scoped, auditable, transactional with Tenant notice, and revocable', async () => {
  const run = Date.now().toString(36);
  const email = name => `maintenance-manager-${name}-${run}@example.invalid`;
  const owner = await account(email('owner'), 'OWNER');
  const manager = await account(email('user'), 'MANAGER');
  const noPermission = await account(email('no-permission'), 'MANAGER');
  const tenant = await account(email('tenant'), 'TENANT');
  const foreignOwner = await account(email('foreign-owner'), 'OWNER');
  const propertyId = `${owner.uid}_assigned`;
  const foreignPropertyId = `${owner.uid}_not_assigned`;
  const roomId = `${owner.uid}_room`;
  const tenantId = `${owner.uid}_tenant`;
  const contractId = `${owner.uid}_contract`;
  const invoiceId = `${owner.uid}_invoice_202612`;
  const requestId = `${owner.uid}_repair`;
  const deniedId = `${owner.uid}_repair_without_permission`;
  const rejectedId = `${owner.uid}_repair_rejected`;
  const racedId = `${owner.uid}_repair_race`;
  const foreignRequestId = `${owner.uid}_repair_foreign`;
  const now = new Date();

  await db.doc(`Properties/${propertyId}`).set({ owner_id: owner.uid, property_name: 'Assigned', property_status: 'ACTIVE' });
  await db.doc(`Properties/${foreignPropertyId}`).set({ owner_id: owner.uid, property_name: 'Not assigned', property_status: 'ACTIVE' });
  await db.doc(`Properties/${foreignOwner.uid}_house`).set({ owner_id: foreignOwner.uid, property_name: 'Foreign', property_status: 'ACTIVE' });
  await db.doc(`Rooms/${roomId}`).set({ property_id: propertyId, room_number: 'M-01', room_status: 'OCCUPIED' });
  await db.doc(`Contracts/${contractId}`).set({
    owner_id: owner.uid, property_id: propertyId, room_id: roomId,
    tenant_id: tenantId, contract_status: 'ACTIVE',
    start_date: new Date('2026-01-01T00:00:00Z'), end_date: new Date('2027-12-31T00:00:00Z'),
    created_at: now, updated_at: now,
  });
  await db.doc(`Invoices/${invoiceId}`).set({
    invoice_id: invoiceId, owner_id: owner.uid, property_id: propertyId,
    room_id: roomId, contract_id: contractId, tenant_id: tenantId,
    invoice_status: 'UNPAID', total_amount: 100000, paid_amount: 0,
    remaining_amount: 100000, issued_at: now, created_at: now,
    updated_at: now, last_payment_transaction_id: '',
  });
  await db.doc(`Tenants/${tenantId}`).set({
    tenant_id: tenantId, owner_id: owner.uid, user_id: tenant.uid,
    link_status: 'LINKED', full_name: 'Repair Tenant', created_for_contract_id: contractId,
  });
  const repair = id => ({
    request_id: id, property_id: propertyId, room_id: roomId, room_code: 'M-01', tenant_id: tenantId,
    issue_type: 'water', title: 'Rò rỉ vòi nước', description: 'Vòi đang rò.',
    request_status: 'PENDING', created_at: now, updated_at: now,
    completed_at: null, image_url: '', manager_id: '', resolution_note: '',
  });
  await db.doc(`MaintenanceRequests/${requestId}`).set(repair(requestId));
  await db.doc(`MaintenanceRequests/${deniedId}`).set({ ...repair(deniedId), request_id: deniedId });
  await db.doc(`MaintenanceRequests/${rejectedId}`).set({ ...repair(rejectedId), request_id: rejectedId });
  await db.doc(`MaintenanceRequests/${racedId}`).set({ ...repair(racedId), request_id: racedId });
  await db.doc(`MaintenanceRequests/${foreignRequestId}`).set({
    ...repair(foreignRequestId), request_id: foreignRequestId,
    property_id: `${foreignOwner.uid}_house`, room_id: 'foreign-room', tenant_id: 'foreign-tenant',
  });

  for (const [uid, permissions] of [[manager.uid, ['maintenance', 'bills', 'contracts']], [noPermission.uid, ['rooms']]]) {
    await db.doc(`ManagerAssignments/${uid}`).set({
      owner_id: owner.uid, firebase_uid: uid, user_id: uid,
      status: 'ACTIVE', account_status: 'ACTIVE', property_ids: [propertyId], permissions,
    });
    await db.doc(`ManagerAssignments/${uid}/properties/${propertyId}`).set({
      owner_id: owner.uid, property_id: propertyId,
    });
  }

  const scopedRead = await read(manager, `MaintenanceRequests/${requestId}`);
  assert.equal(scopedRead.status, 200, await scopedRead.text());
  const scopedList = await queryProperty(manager, propertyId);
  const scopedListBody = await scopedList.text();
  assert.equal(scopedList.status, 200, scopedListBody);
  assert.equal(JSON.parse(scopedListBody).filter(row => row.document).length, 4);
  assert.equal((await read(manager, `MaintenanceRequests/${foreignRequestId}`)).status, 403);
  assert.equal((await queryProperty(manager, foreignPropertyId)).status, 403);
  assert.equal((await read(manager, `MaintenanceRequests/${deniedId}`)).status, 200);
  assert.equal((await read(manager, `Rooms/${roomId}`)).status, 200, 'maintenance permission includes scoped room reads');
  assert.equal((await read(manager, `Tenants/${tenantId}`)).status, 200);
  assert.equal((await read(noPermission, `MaintenanceRequests/${requestId}`)).status, 403);

  const notificationId = `${requestId}_MAINTENANCE_PROCESSING`;
  const managerAccept = await commit(manager, [
    update(`MaintenanceRequests/${requestId}`, {
      request_status: 'PROCESSING', manager_id: manager.uid, resolution_note: 'Đang xử lý.',
    }, ['updated_at']),
    create(`Notifications/${notificationId}`, {
      notification_id: notificationId, notification_type: 'MAINTENANCE_STATUS_UPDATED',
      recipient_user_id: tenant.uid, recipient_role: 'TENANT', owner_id: owner.uid,
      tenant_id: tenantId, maintenance_request_id: requestId,
      title: 'Yêu cầu sửa chữa đã cập nhật',
      body: 'Người phụ trách đã tiếp nhận yêu cầu sửa chữa.',
      is_read: false, read_at: null,
    }, ['created_at']),
  ]);
  assert.equal(managerAccept.status, 200, await managerAccept.text());
  assert.equal((await read(owner, `MaintenanceRequests/${requestId}`)).status, 200);
  assert.equal((await read(tenant, `MaintenanceRequests/${requestId}`)).status, 200);
  assert.equal((await read(tenant, `Notifications/${notificationId}`)).status, 200);
  assert.equal((await commit(manager, [create(
    `ManagerNotificationReads/${manager.uid}/items/${requestId}_MANAGER_MAINTENANCE_PROCESSING`,
    { notification_id: `${requestId}_MANAGER_MAINTENANCE_PROCESSING`, manager_id: manager.uid,
      is_read: true, source_collection: 'MaintenanceRequests', source_id: requestId,
      source_status: 'PROCESSING' },
    ['read_at'],
  )])).status, 200);
  const managerReadState = `ManagerNotificationReads/${manager.uid}/items/${requestId}_MANAGER_MAINTENANCE_PROCESSING`;
  assert.equal((await read(manager, managerReadState)).status, 200);
  assert.equal((await read(noPermission, managerReadState)).status, 403);
  assert.equal((await read(manager, `Invoices/${invoiceId}`)).status, 200,
    'Manager with bills permission can read assigned invoice');
  assert.equal((await read(noPermission, `Invoices/${invoiceId}`)).status, 403);
  const invoiceReadId = `${invoiceId}_MANAGER_INVOICE_ISSUED`;
  const invoiceReadState = `ManagerNotificationReads/${manager.uid}/items/${invoiceReadId}`;
  assert.equal((await commit(manager, [create(invoiceReadState, {
    notification_id: invoiceReadId, manager_id: manager.uid, is_read: true,
    source_collection: 'Invoices', source_id: invoiceId, source_status: 'ISSUED',
  }, ['read_at'])])).status, 200, 'Manager can mark assigned invoice event read');
  assert.equal((await commit(noPermission, [create(
    `ManagerNotificationReads/${noPermission.uid}/items/${invoiceReadId}`,
    { notification_id: invoiceReadId, manager_id: noPermission.uid, is_read: true,
      source_collection: 'Invoices', source_id: invoiceId, source_status: 'ISSUED' },
    ['read_at'],
  )])).status, 403, 'unassigned Manager cannot mark invoice event read');
  const contractReadId = `${contractId}_MANAGER_CONTRACT_CREATED`;
  assert.equal((await commit(manager, [create(
    `ManagerNotificationReads/${manager.uid}/items/${contractReadId}`,
    { notification_id: contractReadId, manager_id: manager.uid, is_read: true,
      source_collection: 'Contracts', source_id: contractId, source_status: 'CREATED' },
    ['read_at'],
  )])).status, 200, 'Manager can mark assigned contract event read');
  const accepted = await (await read(owner, `MaintenanceRequests/${requestId}`)).json();
  assert.equal(accepted.fields.manager_id.stringValue, manager.uid);
  assert.equal(accepted.fields.request_status.stringValue, 'PROCESSING');

  const rejectedNotificationId = `${rejectedId}_MAINTENANCE_REJECTED`;
  const managerReject = await commit(manager, [
    update(`MaintenanceRequests/${rejectedId}`, {
      request_status: 'REJECTED', manager_id: manager.uid,
      resolution_note: 'Không thuộc phạm vi sửa chữa.',
    }, ['updated_at']),
    create(`Notifications/${rejectedNotificationId}`, {
      notification_id: rejectedNotificationId,
      notification_type: 'MAINTENANCE_STATUS_UPDATED',
      recipient_user_id: tenant.uid, recipient_role: 'TENANT', owner_id: owner.uid,
      tenant_id: tenantId, maintenance_request_id: rejectedId,
      title: 'Yêu cầu sửa chữa đã cập nhật',
      body: 'Yêu cầu sửa chữa đã bị từ chối.',
      is_read: false, read_at: null,
    }, ['created_at']),
  ]);
  assert.equal(managerReject.status, 200, await managerReject.text());
  assert.equal((await read(owner, `MaintenanceRequests/${rejectedId}`)).status, 200);
  assert.equal((await read(tenant, `MaintenanceRequests/${rejectedId}`)).status, 200);
  assert.equal((await read(tenant, `Notifications/${rejectedNotificationId}`)).status, 200);
  const rejected = await (await read(owner, `MaintenanceRequests/${rejectedId}`)).json();
  assert.equal(rejected.fields.request_status.stringValue, 'REJECTED');
  assert.equal(rejected.fields.manager_id.stringValue, manager.uid);
  assert.equal((await commit(manager, [update(`MaintenanceRequests/${rejectedId}`, {
    request_status: 'PROCESSING', manager_id: manager.uid,
  }, ['updated_at'])])).status, 403, 'rejected request cannot be reopened');

  const racedNotificationId = `${racedId}_MAINTENANCE_PROCESSING`;
  const ownerWinsRace = await commit(owner, [
    update(`MaintenanceRequests/${racedId}`, {
      request_status: 'PROCESSING', resolution_note: '',
    }, ['updated_at']),
    create(`Notifications/${racedNotificationId}`, {
      notification_id: racedNotificationId,
      notification_type: 'MAINTENANCE_STATUS_UPDATED',
      recipient_user_id: tenant.uid, recipient_role: 'TENANT', owner_id: owner.uid,
      tenant_id: tenantId, maintenance_request_id: racedId,
      title: 'Yêu cầu sửa chữa đã cập nhật',
      body: 'Chủ nhà đã tiếp nhận yêu cầu sửa chữa.',
      is_read: false, read_at: null,
    }, ['created_at']),
  ]);
  assert.equal(ownerWinsRace.status, 200, await ownerWinsRace.text());
  assert.equal((await commit(manager, [update(`MaintenanceRequests/${racedId}`, {
    request_status: 'PROCESSING', manager_id: manager.uid,
  }, ['updated_at'])])).status, 403, 'stale Manager action must not overwrite Owner transition');

  assert.equal((await commit(manager, [update(`MaintenanceRequests/${requestId}`, {
    request_status: 'PENDING', manager_id: manager.uid,
  }, ['updated_at'])])).status, 403, 'invalid transition must fail');
  assert.equal((await commit(manager, [update(`MaintenanceRequests/${requestId}`, {
    request_status: 'COMPLETED', manager_id: 'forged-actor',
  }, ['updated_at', 'completed_at'])])).status, 403, 'forged actor must fail');
  assert.equal((await commit(manager, [update(`MaintenanceRequests/${requestId}`, {
    property_id: foreignPropertyId, manager_id: manager.uid,
  })])).status, 403, 'identity mutation must fail');
  assert.equal((await commit(tenant, [update(`MaintenanceRequests/${requestId}`, {
    request_status: 'COMPLETED',
  })])).status, 403, 'Tenant cannot process requests');
  assert.equal((await commit(noPermission, [update(`MaintenanceRequests/${deniedId}`, {
    request_status: 'PROCESSING', manager_id: noPermission.uid,
  }, ['updated_at'])])).status, 403);

  await db.doc(`ManagerAssignments/${manager.uid}`).update({ permissions: [] });
  assert.equal((await read(manager, `MaintenanceRequests/${requestId}`)).status, 403, 'revoked permission must take effect');
  assert.equal((await commit(manager, [update(`MaintenanceRequests/${requestId}`, {
    request_status: 'COMPLETED', manager_id: manager.uid,
  }, ['updated_at', 'completed_at'])])).status, 403);
  assert.equal((await read(owner, `MaintenanceRequests/${requestId}`)).status, 200, 'Owner access is preserved');
});
