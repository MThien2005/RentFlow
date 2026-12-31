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

const app = initializeApp({ projectId }, 'maintenance-tenant-rules');
const auth = getAuth(app);
const db = getFirestore(app);
const root = `projects/${projectId}/databases/(default)/documents`;
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const name = path => `${root}/${path}`;
const str = value => ({ stringValue: value });
const stamp = value => ({ timestampValue: value.toISOString() });
const headers = user => ({ 'Content-Type': 'application/json', ...(user ? { Authorization: `Bearer ${user.token}` } : {}) });
const read = (user, path) => fetch(`${url}/${path}`, { headers: headers(user) });
const queryTenant = (user, tenantId) => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user), body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: 'MaintenanceRequests' }], where: { fieldFilter: {
      field: { fieldPath: 'tenant_id' }, op: 'EQUAL', value: str(tenantId),
    } },
  } }),
});
const commit = (user, writes) => fetch(`${url}:commit`, {
  method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
});
const requestTime = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });
const encode = value => {
  if (value === null) return { nullValue: null };
  if (typeof value === 'string') return str(value);
  if (typeof value === 'boolean') return { booleanValue: value };
  if (typeof value === 'number') return Number.isInteger(value) ? { integerValue: String(value) } : { doubleValue: value };
  if (value instanceof Date) return stamp(value);
  if (Array.isArray(value)) return { arrayValue: { values: value.map(encode) } };
  return { mapValue: { fields: Object.fromEntries(Object.entries(value).map(([key, item]) => [key, encode(item)])) } };
};
const create = (path, fields, transforms = []) => ({
  update: { name: name(path), fields: Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, encode(value)])) },
  currentDocument: { exists: false },
  ...(transforms.length ? { updateTransforms: transforms } : {}),
});
const update = (path, fields, transforms = []) => ({
  update: { name: name(path), fields: Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, encode(value)])) },
  updateMask: { fieldPaths: Object.keys(fields) },
  currentDocument: { exists: true },
  ...(transforms.length ? { updateTransforms: transforms } : {}),
});

let owner, tenant, otherTenant;
let ownerId;
const tenantProfileId = 'maintenance-linked-profile';
const tenantUserDocId = 'tenant-users-document-id';
const roomId = 'maintenance-linked-room';
const contractId = 'maintenance-linked-contract';
const propertyId = 'maintenance-linked-property';
const requestId = 'MR_rules_maintenance_tenant';

async function account(email, role, documentId) {
  const password = 'Test-only-password-42!';
  const user = await auth.createUser({ email, password, emailVerified: true });
  await db.doc(`Users/${documentId}`).set({ user_id: documentId, firebase_uid: user.uid, email, full_name: 'Rules Test', phone_number: '', role, account_status: 'ACTIVE' });
  await db.doc(`AuthUidMappings/${user.uid}`).set({ user_document_id: documentId, user_id: documentId });
  const response = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  return { uid: user.uid, token: (await response.json()).idToken };
}

before(async () => {
  owner = await account('maintenance-linked-owner@example.invalid', 'OWNER', 'pending-owner-doc');
  ownerId = owner.uid;
  await db.doc('Users/pending-owner-doc').delete();
  await db.doc(`Users/${ownerId}`).set({ user_id: ownerId, firebase_uid: ownerId, email: 'maintenance-linked-owner@example.invalid', full_name: 'Rules Test', phone_number: '', role: 'OWNER', account_status: 'ACTIVE' });
  await db.doc(`AuthUidMappings/${ownerId}`).set({ user_document_id: ownerId, user_id: ownerId });
  tenant = await account('maintenance-linked-tenant@example.invalid', 'TENANT', tenantUserDocId);
  otherTenant = await account('maintenance-other-tenant@example.invalid', 'TENANT', 'other-tenant-user-doc');
  await db.doc(`Properties/${propertyId}`).set({ owner_id: owner.uid, property_name: 'Rules Maintenance', address: 'Emulator', property_status: 'ACTIVE' });
  await db.doc(`Rooms/${roomId}`).set({ property_id: propertyId, room_number: 'M-101', area: 24, base_rent: 1000000, room_status: 'OCCUPIED', note: '' });
  await db.doc(`Tenants/${tenantProfileId}`).set({ tenant_id: tenantProfileId, owner_id: owner.uid, user_id: tenantUserDocId, link_status: 'LINKED', full_name: 'Tenant' });
  await db.doc(`Tenants/other-profile`).set({ tenant_id: 'other-profile', owner_id: owner.uid, user_id: 'other-tenant-user-doc', link_status: 'LINKED' });
  const now = new Date(Date.now() - 60_000);
  const end = new Date(Date.now() + 86400_000);
  await db.doc(`Contracts/${contractId}`).set({ owner_id: owner.uid, property_id: propertyId, room_id: roomId, tenant_id: tenantProfileId, representative_tenant_id: tenantProfileId, contract_status: 'ACTIVE', start_date: now, end_date: end });
  await db.doc(`ContractRoomLocks/${roomId}`).set({ owner_id: owner.uid, property_id: propertyId, room_id: roomId, contract_id: contractId, updated_at: now });
});

after(async () => deleteApp(app));

test('linked Tenant reads only their leased room and scoped repair requests', async () => {
  const room = await read(tenant, `Rooms/${roomId}`);
  const roomBody = await room.text();
  assert.equal(room.status, 200, roomBody);
  assert.equal((await read(otherTenant, `Rooms/${roomId}`)).status, 403);
  const response = await queryTenant(tenant, tenantProfileId);
  const requestBody = await response.text();
  assert.equal(response.status, 200, requestBody);
  assert.equal((await queryTenant(otherTenant, tenantProfileId)).status, 403);
  assert.equal(JSON.parse(requestBody).filter(row => row.document).length, 0);
});

test('Tenant request and Owner notification must be authentic and atomic', async () => {
  const requestFields = {
    request_id: requestId, property_id: propertyId, room_id: roomId, room_code: 'M-101',
    tenant_id: tenantProfileId, issue_type: 'water', title: 'Nước', description: 'Vòi bị rò rỉ.',
    request_status: 'PENDING', completed_at: null, image_url: '', manager_id: '', resolution_note: '',
  };
  const noticeFields = {
    notification_id: `${requestId}_MAINTENANCE_OWNER`, notification_type: 'MAINTENANCE_REQUEST_CREATED',
    recipient_user_id: owner.uid, recipient_role: 'OWNER', owner_id: owner.uid, tenant_id: tenantProfileId,
    maintenance_request_id: requestId, title: 'Yêu cầu sửa chữa mới', body: 'Người thuê đã gửi một yêu cầu sửa chữa.',
    is_read: false, read_at: null,
  };
  const tenantCreateResponse = await commit(tenant, [
    create(`MaintenanceRequests/${requestId}`, requestFields, [requestTime('created_at'), requestTime('updated_at')]),
    create(`Notifications/${requestId}_MAINTENANCE_OWNER`, noticeFields, [requestTime('created_at')]),
  ]);
  assert.equal(tenantCreateResponse.status, 200, await tenantCreateResponse.text());
  assert.equal((await read(owner, `Notifications/${requestId}_MAINTENANCE_OWNER`)).status, 200);
  assert.equal((await read(tenant, `MaintenanceRequests/${requestId}`)).status, 200);
  assert.equal((await commit(tenant, [create(`MaintenanceRequests/${requestId}`, requestFields)])).status, 403);
  assert.equal((await commit(otherTenant, [create('MaintenanceRequests/forged-maintenance-request', {
    ...requestFields, request_id: 'forged-maintenance-request',
  })])).status, 403);
  assert.equal((await commit(tenant, [update(`MaintenanceRequests/${requestId}`, { request_status: 'COMPLETED' })])).status, 403);
  assert.equal((await commit(tenant, [{ delete: name(`MaintenanceRequests/${requestId}`) }])).status, 403);
});

test('Owner status changes require valid lifecycle and a matching Tenant notice', async () => {
  const status = 'PROCESSING';
  const noticeId = `${requestId}_MAINTENANCE_${status}`;
  const notice = {
    notification_id: noticeId, notification_type: 'MAINTENANCE_STATUS_UPDATED',
    recipient_user_id: tenantUserDocId, recipient_role: 'TENANT', owner_id: owner.uid,
    tenant_id: tenantProfileId, maintenance_request_id: requestId,
    title: 'Yêu cầu sửa chữa đã cập nhật', body: 'Chủ nhà đã tiếp nhận yêu cầu sửa chữa.',
    is_read: false, read_at: null,
  };
  const ownerStatusResponse = await commit(owner, [
    update(`MaintenanceRequests/${requestId}`, { request_status: status, resolution_note: 'Đang xử lý.' }, [requestTime('updated_at')]),
    create(`Notifications/${noticeId}`, notice, [requestTime('created_at')]),
  ]);
  assert.equal(ownerStatusResponse.status, 200, await ownerStatusResponse.text());
  assert.equal((await read(tenant, `Notifications/${noticeId}`)).status, 200);
  const completionId = `${requestId}_MAINTENANCE_COMPLETED`;
  assert.equal((await commit(owner, [update(`MaintenanceRequests/${requestId}`, {
    request_status: 'COMPLETED', resolution_note: 'Đã sửa xong.',
  }, [requestTime('updated_at'), requestTime('completed_at')])])).status, 403,
    'A linked Tenant must receive a notification in the same commit.');
  const completionNotice = {
    ...notice, notification_id: completionId, maintenance_request_id: requestId,
    body: 'Yêu cầu sửa chữa đã hoàn thành.',
  };
  assert.equal((await commit(owner, [
    update(`MaintenanceRequests/${requestId}`, {
      request_status: 'COMPLETED', resolution_note: 'Đã sửa xong.',
    }, [requestTime('updated_at'), requestTime('completed_at')]),
    create(`Notifications/${completionId}`, completionNotice, [requestTime('created_at')]),
  ])).status, 200);
  assert.equal((await commit(tenant, [update(`MaintenanceRequests/${requestId}`, { request_status: 'COMPLETED' })])).status, 403);
  assert.equal((await commit(owner, [update(`MaintenanceRequests/${requestId}`, { request_status: 'PENDING', resolution_note: '' }, [requestTime('updated_at')])])).status, 403);
  assert.equal((await commit(otherTenant, [create('Notifications/forged-maintenance-notice', notice)])).status, 403);
});

test('Owner rejection is notified to the linked Tenant and cannot be reopened', async () => {
  const rejectedId = `${requestId}_reject`;
  const rejectedNoticeId = `${rejectedId}_MAINTENANCE_OWNER`;
  const requestFields = {
    request_id: rejectedId, property_id: propertyId, room_id: roomId, room_code: 'M-101',
    tenant_id: tenantProfileId, issue_type: 'electricity', title: 'Điện',
    description: 'Ổ cắm phát tia lửa.', request_status: 'PENDING', completed_at: null,
    image_url: '', manager_id: '', resolution_note: '',
  };
  const ownerNotice = {
    notification_id: rejectedNoticeId, notification_type: 'MAINTENANCE_REQUEST_CREATED',
    recipient_user_id: owner.uid, recipient_role: 'OWNER', owner_id: owner.uid,
    tenant_id: tenantProfileId, maintenance_request_id: rejectedId,
    title: 'Yêu cầu sửa chữa mới', body: 'Người thuê đã gửi một yêu cầu sửa chữa.',
    is_read: false, read_at: null,
  };
  assert.equal((await commit(tenant, [
    create(`MaintenanceRequests/${rejectedId}`, requestFields, [requestTime('created_at'), requestTime('updated_at')]),
    create(`Notifications/${rejectedNoticeId}`, ownerNotice, [requestTime('created_at')]),
  ])).status, 200);
  const status = 'REJECTED';
  const statusNoticeId = `${rejectedId}_MAINTENANCE_${status}`;
  const statusNotice = {
    notification_id: statusNoticeId, notification_type: 'MAINTENANCE_STATUS_UPDATED',
    recipient_user_id: tenantUserDocId, recipient_role: 'TENANT', owner_id: owner.uid,
    tenant_id: tenantProfileId, maintenance_request_id: rejectedId,
    title: 'Yêu cầu sửa chữa đã cập nhật', body: 'Chủ nhà đã từ chối yêu cầu sửa chữa.',
    is_read: false, read_at: null,
  };
  assert.equal((await commit(owner, [
    update(`MaintenanceRequests/${rejectedId}`, {
      request_status: status, resolution_note: 'Ngoài phạm vi sửa chữa.',
    }, [requestTime('updated_at')]),
    create(`Notifications/${statusNoticeId}`, statusNotice, [requestTime('created_at')]),
  ])).status, 200);
  assert.equal((await read(tenant, `Notifications/${statusNoticeId}`)).status, 200);
  assert.equal((await commit(owner, [update(`MaintenanceRequests/${rejectedId}`, {
    request_status: 'PROCESSING', resolution_note: '',
  }, [requestTime('updated_at')])])).status, 403);
});
