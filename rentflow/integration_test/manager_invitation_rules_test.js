'use strict';

const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const { resolve } = require('node:path');
const functionsRequire = createRequire(resolve('functions/package.json'));
const { initializeApp, deleteApp } = functionsRequire('firebase-admin/app');
const { getAuth } = functionsRequire('firebase-admin/auth');
const { getFirestore, Timestamp } = functionsRequire('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the demo-rentflow Firestore and Auth emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const firestore = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const doc = path => `${root}/${path}`;
const str = value => ({ stringValue: value });
const stamp = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });
const value = input => {
  if (input === null) return { nullValue: null };
  if (typeof input === 'string') return str(input);
  if (typeof input === 'boolean') return { booleanValue: input };
  if (Number.isInteger(input)) return { integerValue: String(input) };
  if (input instanceof Date) return { timestampValue: input.toISOString() };
  if (Array.isArray(input)) return { arrayValue: { values: input.map(value) } };
  throw new TypeError(`Unsupported test value: ${typeof input}`);
};
const fields = object => Object.fromEntries(Object.entries(object).map(([key, item]) => [key, value(item)]));
const headers = user => ({ 'Content-Type': 'application/json', ...(user ? { Authorization: `Bearer ${user.token}` } : {}) });
const commit = (user, writes) => fetch(`${firestore}:commit`, {
  method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
});
const read = (user, path) => fetch(`${firestore}/${path}`, { headers: headers(user) });
const create = (path, data, timestamps = []) => ({
  update: { name: doc(path), fields: fields(data) },
  currentDocument: { exists: false },
  ...(timestamps.length ? { updateTransforms: timestamps.map(stamp) } : {}),
});
const update = (path, data, timestamps = []) => ({
  update: { name: doc(path), fields: fields(data) },
  updateMask: { fieldPaths: Object.keys(data) },
  currentDocument: { exists: true },
  ...(timestamps.length ? { updateTransforms: timestamps.map(stamp) } : {}),
});

async function account(email) {
  const password = 'Emulator-only-manager-test-42!';
  const user = await auth.createUser({ email, password, emailVerified: true });
  const response = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }) },
  );
  assert.equal(response.status, 200);
  return { uid: user.uid, email, token: (await response.json()).idToken };
}

async function seedOwner(owner) {
  await db.doc(`Users/${owner.uid}`).set({
    user_id: owner.uid, firebase_uid: owner.uid, full_name: 'Owner',
    email: owner.email, phone_number: '', role: 'OWNER', account_status: 'ACTIVE',
  });
  await db.doc(`AuthUidMappings/${owner.uid}`).set({
    user_document_id: owner.uid, user_id: owner.uid,
  });
  await db.doc(`Properties/${owner.uid}_house`).set({
    owner_id: owner.uid, property_name: 'Nhà trọ mẫu', address: 'Địa chỉ',
    contact_info: {}, note: '', property_status: 'ACTIVE', floor_count: 2,
  });
  await db.doc(`Properties/${owner.uid}_house2`).set({
    owner_id: owner.uid, property_name: 'Nhà trọ thứ hai', address: 'Địa chỉ 2',
    contact_info: {}, note: '', property_status: 'ACTIVE', floor_count: 1,
  });
  await db.doc(`Properties/${owner.uid}_house3`).set({
    owner_id: owner.uid, property_name: 'Nhà trọ chưa phân công', address: 'Địa chỉ 3',
    contact_info: {}, note: '', property_status: 'ACTIVE', floor_count: 1,
  });
}

after(async () => deleteApp(app));

test('Owner invitation activates a verified Manager once and scopes access', async () => {
  const run = Date.now().toString(36);
  const email = name => `manager-${name}-${run}@example.invalid`;
  const assignedServiceId = `assigned-property-service-${run}`;
  const assignedRoomServiceId = `assigned-room-service-${run}`;
  const legacyAssignedRoomServiceId = `legacy-assigned-room-service-${run}`;
  const crossScopeRoomServiceId = `cross-scope-room-service-${run}`;
  const legacyApplicationId = `legacy-applied-service-${run}`;
  const unassignedServiceId = `unassigned-property-service-${run}`;
  const managerServiceId = `manager-owned-service-${run}`;
  const managerApplicationId = `manager-room-application-${run}`;
  const afterRevokeServiceId = `manager-service-after-revoke-${run}`;
  const owner = await account(email('owner'));
  const outsider = await account(email('outsider'));
  const tenant = await account(email('tenant'));
  const wrongEmail = await account(email('wrong-email'));
  const expiredUser = await account(email('expired'));
  await seedOwner(owner);
  const expiredCode = require('node:crypto').randomBytes(32).toString('hex');
  await db.doc(`ManagerInvitations/${expiredCode}`).set({
    owner_id: owner.uid, email: expiredUser.email, full_name: 'Expired Manager',
    phone_number: '', property_ids: [`${owner.uid}_house`],
    primary_property_id: `${owner.uid}_house`, permissions: ['rooms'],
    status: 'PENDING', created_by: owner.uid,
    created_at: new Date(Date.now() - 8 * 24 * 60 * 60 * 1000),
    updated_at: new Date(Date.now() - 8 * 24 * 60 * 60 * 1000),
    expires_at: new Date(Date.now() - 60 * 1000),
  });
  assert.equal(
    (await read(expiredUser, `ManagerInvitations/${expiredCode}`)).status,
    403,
    'expired invitation must not be readable by its matching email',
  );
  const expiredActivation = await commit(expiredUser, [create(
    `Users/${expiredUser.uid}`,
    { user_id: expiredUser.uid, firebase_uid: expiredUser.uid,
      full_name: 'Expired Manager', email: expiredUser.email, phone_number: '',
      role: 'MANAGER', account_status: 'ACTIVE', manager_invitation_id: expiredCode },
    ['created_at', 'updated_at'],
  )]);
  assert.equal(expiredActivation.status, 403, 'expired invitation cannot activate');
  await db.doc(`Users/${tenant.uid}`).set({
    user_id: tenant.uid, firebase_uid: tenant.uid, full_name: 'Tenant',
    email: tenant.email, phone_number: '', role: 'TENANT', account_status: 'ACTIVE',
  });
  await db.doc(`AuthUidMappings/${tenant.uid}`).set({
    user_document_id: tenant.uid, user_id: tenant.uid,
  });
  await db.doc(`Rooms/${owner.uid}_room`).set({
    property_id: `${owner.uid}_house`, room_number: 'A01', room_status: 'AVAILABLE',
  });
  await db.doc(`Rooms/${owner.uid}_room3`).set({
    property_id: `${owner.uid}_house3`, room_number: 'C01', room_status: 'AVAILABLE',
  });
  await db.doc(`Services/${assignedServiceId}`).set({
    owner_id: owner.uid, service_name: 'Internet', service_status: 'ACTIVE',
    scope_type: 'SELECTED_PROPERTIES', property_ids: [`${owner.uid}_house`],
  });
  await db.doc(`Services/${unassignedServiceId}`).set({
    owner_id: owner.uid, service_name: 'Other property', service_status: 'ACTIVE',
    scope_type: 'SELECTED_PROPERTIES', property_ids: [`${owner.uid}_house3`],
  });
  await db.doc(`Services/${assignedRoomServiceId}`).set({
    owner_id: owner.uid, service_name: 'Room scoped service',
    service_status: 'ACTIVE', scope_type: 'SELECTED_ROOMS',
    property_ids: [], room_ids: [`${owner.uid}_room`],
    billing_property_ids: [`${owner.uid}_house`],
  });
  await db.doc(`Services/${legacyAssignedRoomServiceId}`).set({
    owner_id: owner.uid, service_name: 'Legacy room scoped service',
    service_status: 'ACTIVE', scope_type: 'SELECTED_ROOMS',
    property_ids: [], room_ids: [`${owner.uid}_room`],
  });
  await db.doc(`Services/${crossScopeRoomServiceId}`).set({
    owner_id: owner.uid, service_name: 'Cross scope service',
    service_status: 'ACTIVE', scope_type: 'SELECTED_ROOMS',
    property_ids: [], room_ids: [`${owner.uid}_room`, `${owner.uid}_room3`],
    billing_property_ids: [`${owner.uid}_house`, `${owner.uid}_house3`],
  });
  // Legacy AppliedServices may omit owner_id; property-scoped rules still
  // authorize the document without requiring a backfill.
  await db.doc(`AppliedServices/${legacyApplicationId}`).set({
    service_id: assignedRoomServiceId, property_id: `${owner.uid}_house`,
    room_id: `${owner.uid}_room`, price: 125000,
    effective_from: new Date('2026-01-01T00:00:00.000Z'), effective_to: null,
  });
  await db.doc('UtilityReadings/assigned-property-reading').set({
    owner_id: owner.uid, property_id: `${owner.uid}_house`,
    room_id: `${owner.uid}_room`, utility_type: 'ELECTRICITY',
    reading_status: 'CONFIRMED', current_reading: 42,
  });
  await db.doc(`Contracts/${owner.uid}_contract`).set({
    owner_id: owner.uid, property_id: `${owner.uid}_house`,
    room_id: `${owner.uid}_room`, tenant_id: 'tenant-profile',
    representative_tenant_id: 'tenant-profile',
    contract_status: 'ACTIVE', monthly_rent: 1000000,
    start_date: new Date('2020-01-01T00:00:00.000Z'),
    end_date: new Date('2035-01-01T00:00:00.000Z'), move_out_date: null,
  });
  await db.doc('Tenants/tenant-profile').set({
    owner_id: owner.uid,
    tenant_id: 'tenant-profile',
    created_for_contract_id: `${owner.uid}_contract`,
    full_name: 'Tenant Profile', phone_number: '0900000000',
    email: tenant.email, link_status: 'LINKED', user_id: tenant.uid,
  });
  await db.doc(`Invoices/${owner.uid}_invoice`).set({
    invoice_id: `${owner.uid}_invoice`,
    owner_id: owner.uid,
    property_id: `${owner.uid}_house`,
    room_id: `${owner.uid}_room`,
    tenant_id: 'tenant-profile',
    tenant_name: 'Tenant Profile',
    contract_id: `${owner.uid}_contract`,
    invoice_status: 'UNPAID',
  });
  await db.doc(`Invoices/${outsider.uid}_invoice`).set({
    owner_id: outsider.uid,
    property_id: `${outsider.uid}_house`,
    room_id: `${outsider.uid}_room`,
  });
  const code = require('node:crypto').randomBytes(32).toString('hex');
  const invite = {
    owner_id: owner.uid, email: email('invited'),
    full_name: 'Invited Staff', phone_number: '0900000000',
    property_ids: [`${owner.uid}_house`, `${owner.uid}_house2`],
    primary_property_id: `${owner.uid}_house`,
    permissions: ['rooms', 'tenants', 'contracts', 'bills', 'maintenance',
      'services', 'utilityReadings'],
    status: 'PENDING', created_by: owner.uid,
    expires_at: new Date(Date.now() + 6 * 24 * 60 * 60 * 1000),
  };
  const made = await commit(owner, [
    create(`ManagerInvitations/${code}`, invite, ['created_at', 'updated_at']),
    create(`ManagerInvitations/${code}/properties/${owner.uid}_house`, {
      owner_id: owner.uid, property_id: `${owner.uid}_house`,
    }, ['created_at']),
    create(`ManagerInvitations/${code}/properties/${owner.uid}_house2`, {
      owner_id: owner.uid, property_id: `${owner.uid}_house2`,
    }, ['created_at']),
  ]);
  assert.equal(made.status, 200, await made.text());
  // Owners must be able to revoke a permission on a still-pending invite.
  // This mirrors the edit-permissions action in ManagerDetailPage.
  const pendingPermissionUpdate = await commit(owner, [update(
    `ManagerInvitations/${code}`,
    { permissions: invite.permissions.filter(permission => permission !== 'services') },
    ['updated_at'],
  )]);
  assert.equal(pendingPermissionUpdate.status, 200, await pendingPermissionUpdate.text());
  const restoredPermission = await commit(owner, [update(
    `ManagerInvitations/${code}`,
    { permissions: invite.permissions },
    ['updated_at'],
  )]);
  assert.equal(restoredPermission.status, 200, await restoredPermission.text());
  const fullPendingUpdate = await commit(owner, [update(
    `ManagerInvitations/${code}`,
    {
      full_name: invite.full_name,
      phone_number: invite.phone_number,
      property_ids: invite.property_ids,
      primary_property_id: invite.primary_property_id,
      permissions: invite.permissions.filter(permission => permission !== 'services'),
      status: 'PENDING',
    },
    ['updated_at'],
  )]);
  assert.equal(fullPendingUpdate.status, 200, await fullPendingUpdate.text());
  const restoreFullPendingUpdate = await commit(owner, [update(
    `ManagerInvitations/${code}`,
    {
      full_name: invite.full_name,
      phone_number: invite.phone_number,
      property_ids: invite.property_ids,
      primary_property_id: invite.primary_property_id,
      permissions: invite.permissions,
      status: 'PENDING',
    },
    ['updated_at'],
  )]);
  assert.equal(restoreFullPendingUpdate.status, 200, await restoreFullPendingUpdate.text());
  const revokedInviteCode = require('node:crypto').randomBytes(32).toString('hex');
  const revokedInviteEmail = email('revoked-invite');
  const revokedInvite = { ...invite, email: revokedInviteEmail };
  assert.equal((await commit(owner, [
    create(`ManagerInvitations/${revokedInviteCode}`, revokedInvite,
      ['created_at', 'updated_at']),
    create(`ManagerInvitations/${revokedInviteCode}/properties/${owner.uid}_house`, {
      owner_id: owner.uid, property_id: `${owner.uid}_house`,
    }, ['created_at']),
  ])).status, 200);
  const revokeInvite = await commit(owner, [update(
    `ManagerInvitations/${revokedInviteCode}`, { status: 'REVOKED' }, ['updated_at'],
  )]);
  assert.equal(revokeInvite.status, 200, await revokeInvite.text());
  const revokedInviteUser = await account(revokedInviteEmail);
  assert.equal((await read(revokedInviteUser,
    `ManagerInvitations/${revokedInviteCode}`)).status, 403,
    'A revoked invite must no longer be usable by its email recipient');
  assert.equal((await read(null, `ManagerInvitations/${code}`)).status, 403);
  assert.equal((await read(outsider, `ManagerInvitations/${code}`)).status, 403);
  assert.equal((await read(tenant, `ManagerInvitations/${code}`)).status, 403);
  const selfRegistration = await commit(tenant, [create(`Users/${tenant.uid}`, {
    user_id: tenant.uid, firebase_uid: tenant.uid, full_name: 'Self Manager',
    email: tenant.email, phone_number: '', role: 'MANAGER', account_status: 'ACTIVE',
    manager_invitation_id: code,
  }, ['created_at', 'updated_at'])]);
  assert.equal(selfRegistration.status, 403);
  const wrongEmailActivation = await commit(wrongEmail, [create(`Users/${wrongEmail.uid}`, {
    user_id: wrongEmail.uid, firebase_uid: wrongEmail.uid, full_name: invite.full_name,
    email: wrongEmail.email, phone_number: invite.phone_number, role: 'MANAGER',
    account_status: 'ACTIVE', manager_invitation_id: code,
  }, ['created_at', 'updated_at'])]);
  assert.equal(wrongEmailActivation.status, 403);
  const overwriteOwnerRole = await commit(owner, [create(`Users/${owner.uid}`, {
    user_id: owner.uid, firebase_uid: owner.uid, full_name: 'Owner',
    email: owner.email, phone_number: '', role: 'MANAGER', account_status: 'ACTIVE',
    manager_invitation_id: code,
  }, ['created_at', 'updated_at'])]);
  assert.equal(overwriteOwnerRole.status, 403);

  const manager = await account(invite.email);
  const inviteData = (await db.doc(`ManagerInvitations/${code}`).get()).data();
  const activation = await commit(manager, [
    create(`Users/${manager.uid}`, {
      user_id: manager.uid, firebase_uid: manager.uid, full_name: invite.full_name,
      email: invite.email, phone_number: invite.phone_number, role: 'MANAGER',
      account_status: 'ACTIVE', manager_invitation_id: code,
    }, ['created_at', 'updated_at']),
    create(`AuthUidMappings/${manager.uid}`, {
      user_document_id: manager.uid, user_id: manager.uid,
    }, ['created_at']),
    create(`AuthEmailReservations/${invite.email}`, { firebase_uid: manager.uid }, ['created_at']),
    create(`ManagerAssignments/${manager.uid}`, {
      owner_id: owner.uid, firebase_uid: manager.uid, user_id: manager.uid,
      email: invite.email, full_name: invite.full_name, phone_number: invite.phone_number,
      property_ids: invite.property_ids, permissions: invite.permissions,
      status: 'ACTIVE', account_status: 'ACTIVE',
      invitation_id: code, created_at: inviteData.created_at.toDate(),
    }, ['updated_at']),
    create(`ManagerAssignments/${manager.uid}/properties/${owner.uid}_house`, {
      owner_id: owner.uid, property_id: `${owner.uid}_house`,
    }, ['created_at']),
    create(`ManagerAssignments/${manager.uid}/properties/${owner.uid}_house2`, {
      owner_id: owner.uid, property_id: `${owner.uid}_house2`,
    }, ['created_at']),
    update(`ManagerInvitations/${code}`, {
      status: 'USED', manager_uid: manager.uid,
    }, ['used_at', 'updated_at']),
  ]);
  assert.equal(activation.status, 200, await activation.text());
  assert.equal((await read(manager, `ManagerAssignments/${manager.uid}`)).status, 200);
  assert.equal((await read(manager, `Properties/${owner.uid}_house`)).status, 200);
  assert.equal((await read(manager, `Properties/${owner.uid}_house2`)).status, 200);
  assert.equal((await read(manager, `Rooms/${owner.uid}_room`)).status, 200);
  assert.equal((await read(manager, `Contracts/${owner.uid}_contract`)).status, 200);
  assert.equal((await read(manager, 'Tenants/tenant-profile')).status, 200);
  assert.equal((await read(manager, `Invoices/${owner.uid}_invoice`)).status, 200);
  assert.equal((await read(manager, `Services/${assignedServiceId}`)).status, 200);
  assert.equal((await read(manager, `Services/${unassignedServiceId}`)).status, 403);
  assert.equal((await read(manager, 'UtilityReadings/assigned-property-reading')).status, 200);

  const assignmentNotificationId = `${manager.uid}_ASSIGNMENT_UPDATED`;
  const assignmentNotice = await commit(owner, [
    update(`ManagerAssignments/${manager.uid}`, {
      phone_number: '0900000001',
      permissions: invite.permissions,
      property_ids: invite.property_ids,
    }, ['updated_at']),
    create(`Notifications/${assignmentNotificationId}`, {
      notification_id: assignmentNotificationId,
      notification_type: 'MANAGER_ASSIGNMENT_UPDATED',
      recipient_role: 'MANAGER', recipient_manager_id: manager.uid,
      owner_id: owner.uid, title: 'Phân công hoặc quyền đã thay đổi',
      body: 'Chủ nhà vừa cập nhật nhà trọ hoặc quyền truy cập của bạn.',
      is_read: false, read_at: null,
    }, ['created_at']),
  ]);
  assert.equal(assignmentNotice.status, 200, await assignmentNotice.text());
  assert.equal((await read(manager, `Notifications/${assignmentNotificationId}`)).status, 200);
  assert.equal((await read(outsider, `Notifications/${assignmentNotificationId}`)).status, 403);
  const managerMarksAssignmentRead = await commit(manager, [update(
    `Notifications/${assignmentNotificationId}`,
    { is_read: true }, ['read_at'],
  )]);
  assert.equal(managerMarksAssignmentRead.status, 200, await managerMarksAssignmentRead.text());
  const readAssignmentNotice = await read(manager, `Notifications/${assignmentNotificationId}`);
  assert.equal(readAssignmentNotice.status, 200);
  assert.equal((await readAssignmentNotice.json()).fields.is_read.booleanValue, true);

  const managerService = {
    owner_id: owner.uid,
    created_by: manager.uid,
    service_name: 'Manager Wi-Fi',
    description: 'Dịch vụ thuộc nhà được giao',
    pricing_type: 'FIXED',
    price: 125000,
    unit: 'phòng/tháng',
    service_status: 'ACTIVE',
    scope_type: 'SELECTED_PROPERTIES',
    property_ids: [`${owner.uid}_house`],
    room_ids: [],
  };
  const serviceWrite = await commit(manager, [
    create(`Services/${managerServiceId}`, managerService, ['created_at', 'updated_at']),
    create(`AppliedServices/${managerApplicationId}`, {
      owner_id: owner.uid,
      service_id: managerServiceId, property_id: `${owner.uid}_house`,
      room_id: `${owner.uid}_room`, price: 125000, effective_to: null,
    }, ['effective_from']),
  ]);
  assert.equal(serviceWrite.status, 200, await serviceWrite.text());
  assert.equal((await read(owner, `Services/${managerServiceId}`)).status, 200,
    'Owner must see service created by Manager');
  assert.equal((await read(owner, `AppliedServices/${managerApplicationId}`)).status, 200);
  assert.equal((await read(manager, `AppliedServices/${managerApplicationId}`)).status, 200,
    'Manager must read an applied service for an assigned property');
  const managerApplications = await fetch(`${firestore}:runQuery`, {
    method: 'POST', headers: headers(manager),
    body: JSON.stringify({ structuredQuery: {
      from: [{ collectionId: 'AppliedServices' }],
      where: { compositeFilter: {
        op: 'AND', filters: [
          { fieldFilter: {
            field: { fieldPath: 'property_id' }, op: 'EQUAL',
            value: str(`${owner.uid}_house`),
          } },
          { fieldFilter: {
            field: { fieldPath: 'owner_id' }, op: 'EQUAL',
            value: str(owner.uid),
          } },
        ],
      } },
    } }),
  });
  assert.equal(managerApplications.status, 200, await managerApplications.text());

  const managerInvoiceId = `${owner.uid}_room_202612`;
  const invoiceDetails = [
    {
      invoice_detail_id: `${managerInvoiceId}_0`, fee_type: 'RENT',
      description: 'Tiền thuê phòng', quantity: 1, unit_price: 1000000,
      amount: 1000000, unit: 'tháng', monthly_rent_snapshot: 1000000,
      rent_calculation_method: 'FULL_MONTH', rent_days: 31,
      rent_period_days: 31, rent_start_date: new Date('2026-12-01T00:00:00.000Z'),
      rent_end_date: new Date('2026-12-31T00:00:00.000Z'),
    },
    {
      invoice_detail_id: `${managerInvoiceId}_ELECTRICITY`, fee_type: 'ELECTRICITY',
      description: 'Tiền điện', quantity: 1, unit_price: 100000, amount: 100000,
      unit: 'tháng', utility_type: 'ELECTRICITY', utility_billing_mode: 'FIXED_PER_ROOM',
      utility_price_source: 'OWNER_INVOICE_INPUT', service_id: null,
      applied_service_id: null, utility_reading_id: null, utility_rate_id: null,
      previous_reading: null, current_reading: null, person_count: null,
    },
    {
      invoice_detail_id: `${managerInvoiceId}_WATER`, fee_type: 'WATER',
      description: 'Tiền nước', quantity: 1, unit_price: 200000, amount: 200000,
      unit: 'tháng', utility_type: 'WATER', utility_billing_mode: 'FIXED_PER_ROOM',
      utility_price_source: 'OWNER_INVOICE_INPUT', service_id: null,
      applied_service_id: null, utility_reading_id: null, utility_rate_id: null,
      previous_reading: null, current_reading: null, person_count: null,
    },
  ].map(line => ({
    ...line,
    invoice_id: managerInvoiceId,
    contract_id: `${owner.uid}_contract`,
    tenant_id: 'tenant-profile', tenant_user_id: tenant.uid,
    owner_id: owner.uid, property_id: `${owner.uid}_house`,
    billing_period: '12/2026',
  }));
  const managerInvoice = {
    invoice_id: managerInvoiceId,
    room_id: `${owner.uid}_room`, contract_id: `${owner.uid}_contract`,
    tenant_id: 'tenant-profile', tenant_user_id: tenant.uid,
    owner_id: owner.uid, property_id: `${owner.uid}_house`,
    property_name: 'Nhà trọ mẫu', room_code: 'A01', tenant_name: 'Tenant Profile',
    monthly_rent_snapshot: 1000000, rent_calculation_method: 'FULL_MONTH',
    rent_days: 31, rent_period_days: 31,
    rent_start_date: new Date('2026-12-01T00:00:00.000Z'),
    rent_end_date: new Date('2026-12-31T00:00:00.000Z'),
    electricity_billing_mode: 'FIXED_PER_ROOM', water_billing_mode: 'FIXED_PER_ROOM',
    electricity_person_count: null, water_person_count: null,
    billing_period: '12/2026',
    period_start: new Date('2026-12-01T00:00:00.000Z'),
    period_end: new Date('2026-12-31T00:00:00.000Z'),
    total_amount: 1300000, detail_count: 3,
    detail_ids: invoiceDetails.map(line => line.invoice_detail_id),
    planned_detail_amounts: invoiceDetails.map(line => line.amount),
    staged_detail_count: 0, staged_total_amount: 0,
    created_by: manager.uid, due_date: new Date('2027-01-05T00:00:00.000Z'),
    invoice_status: 'DRAFT', issued_at: null,
    cancellation_reason: null, confirmed_by: null,
  };
  const managerContractId = `${owner.uid}_contract`;
  await db.doc(`ContractBillingSummaries/${managerContractId}`).set({
    contract_id: managerContractId, owner_id: owner.uid,
    unpaid_invoice_count: 0, initialized: true, schema_version: 2,
    updated_at: new Date(), last_operation_type: 'MIGRATION',
    last_operation_id: managerContractId, last_invoice_id: '',
  });
  const bypass = await commit(manager, [
    create(`Invoices/${managerInvoiceId}`, managerInvoice, ['created_at', 'updated_at']),
    ...invoiceDetails.map((line, lineIndex) => create(`InvoiceDetails/${line.invoice_detail_id}`, {
      ...line, line_index: lineIndex,
    })),
    update(`ContractBillingSummaries/${managerContractId}`, {
      unpaid_invoice_count: 1, last_operation_type: 'INVOICE_ISSUED',
      last_operation_id: managerInvoiceId, last_invoice_id: managerInvoiceId,
    }, ['updated_at']),
    create(`Notifications/${managerInvoiceId}_OWNER`, {
      notification_id: `${managerInvoiceId}_OWNER`, notification_type: 'INVOICE_ISSUED',
      recipient_user_id: owner.uid, recipient_role: 'OWNER', owner_id: owner.uid,
      tenant_id: 'tenant-profile', invoice_id: managerInvoiceId,
      billing_period: '12/2026', title: 'Hóa đơn đã phát hành',
      body: 'Đã phát hành hóa đơn kỳ 12/2026.', is_read: false, read_at: null,
    }, ['created_at']),
    create(`Notifications/${managerInvoiceId}_TENANT`, {
      notification_id: `${managerInvoiceId}_TENANT`, notification_type: 'INVOICE_ISSUED',
      recipient_user_id: tenant.uid, recipient_role: 'TENANT', owner_id: owner.uid,
      tenant_id: 'tenant-profile', invoice_id: managerInvoiceId,
      billing_period: '12/2026', title: 'Hóa đơn mới',
      body: 'Hóa đơn kỳ 12/2026 đã được phát hành.', is_read: false, read_at: null,
    }, ['created_at']),
  ]);
  assert.equal(bypass.status, 403, await bypass.text());
  assert.equal((await db.doc(`Invoices/${managerInvoiceId}`).get()).exists, false);
  assert.equal((await db.doc(`InvoiceDetails/${managerInvoiceId}_0`).get()).exists, false);
  assert.equal((await db.doc(`Notifications/${managerInvoiceId}_TENANT`).get()).exists, false);
  assert.equal((await read(manager, 'PaymentTransactions/anything')).status, 403);
  const outOfScopeService = await commit(manager, [create(
    'Services/manager-out-of-scope-service',
    { ...managerService, property_ids: [`${owner.uid}_house3`] },
    ['created_at', 'updated_at'],
  )]);
  assert.equal(outOfScopeService.status, 403);
  assert.equal((await commit(manager, [create(
    'Services/manager-forged-owner-service',
    { ...managerService, owner_id: manager.uid },
    ['created_at', 'updated_at'],
  )])).status, 403);

  const readingId = `${owner.uid}_room_209901_ELECTRICITY`;
  const managerReading = {
    room_id: `${owner.uid}_room`, property_id: `${owner.uid}_house`,
    utility_type: 'ELECTRICITY', unit: 'kWh', billing_period: '01/2099',
    period_month: '01', period_year: '2099', period_start: new Date('2099-01-01T00:00:00Z'),
    previous_reading: 40, current_reading: 55, previous_reading_id: null,
    reading_status: 'CONFIRMED', recorded_by: manager.uid, confirmed_by: manager.uid,
    note: 'Ghi bởi Manager',
  };
  const readingWrite = await commit(manager, [
    create(`UtilityReadings/${readingId}`, managerReading,
      ['recorded_at', 'confirmed_at']),
    create(`UtilityReadingLocks/${owner.uid}_room_ELECTRICITY`, {
      owner_id: owner.uid, property_id: `${owner.uid}_house`, room_id: `${owner.uid}_room`,
      utility_type: 'ELECTRICITY', current_reading_id: readingId,
    }, ['updated_at']),
  ]);
  assert.equal(readingWrite.status, 200, await readingWrite.text());
  assert.equal((await read(owner, `UtilityReadings/${readingId}`)).status, 200,
    'Owner must see Manager utility reading');
  const advancedReadingId = `${owner.uid}_room_209902_ELECTRICITY`;
  const advanceExistingLock = await commit(manager, [
    create(`UtilityReadings/${advancedReadingId}`, {
      ...managerReading,
      billing_period: '02/2099', period_month: '02',
      period_start: new Date('2099-02-01T00:00:00Z'),
      previous_reading: 55, current_reading: 70,
      previous_reading_id: readingId,
    }, ['recorded_at', 'confirmed_at']),
    update(`UtilityReadingLocks/${owner.uid}_room_ELECTRICITY`, {
      current_reading_id: advancedReadingId,
    }, ['updated_at']),
  ]);
  assert.equal(advanceExistingLock.status, 200, await advanceExistingLock.text());
  assert.equal((await read(owner, `UtilityReadings/${advancedReadingId}`)).status, 200,
    'Owner must see Manager reading that advanced an existing meter lock');
  const correctedReadingId = advancedReadingId;
  const correctedAdjustmentId = `${correctedReadingId}_edit_000001`;
  const brokenContinuity = await commit(manager, [
    update(`UtilityReadings/${correctedReadingId}`, {
      previous_reading: 54,
      current_reading: 72,
      adjustment_revision: 1,
      last_adjustment_id: correctedAdjustmentId,
    }),
    create(`UtilityReadingAdjustments/${correctedAdjustmentId}`, {
      adjustment_id: correctedAdjustmentId,
      target_reading_id: correctedReadingId,
      room_id: `${owner.uid}_room`, property_id: `${owner.uid}_house`,
      utility_type: 'ELECTRICITY', billing_period: '02/2099',
      source_reading_id: readingId,
      original_previous_reading: 55, adjusted_previous_reading: 54,
      original_current_reading: 70, adjusted_current_reading: 72,
      reason: 'Không được làm đứt tính liên tục giữa các kỳ',
      created_by: manager.uid,
    }, ['created_at']),
  ]);
  assert.equal(brokenContinuity.status, 403,
    'A correction must keep the current-period opening meter equal to the preceding confirmed closing meter');
  const correctedReading = await commit(manager, [
    update(`UtilityReadings/${correctedReadingId}`, {
      current_reading: 72,
      adjustment_revision: 1,
      last_adjustment_id: correctedAdjustmentId,
    }),
    create(`UtilityReadingAdjustments/${correctedAdjustmentId}`, {
      adjustment_id: correctedAdjustmentId,
      target_reading_id: correctedReadingId,
      room_id: `${owner.uid}_room`, property_id: `${owner.uid}_house`,
      utility_type: 'ELECTRICITY', billing_period: '02/2099',
      source_reading_id: readingId,
      original_previous_reading: 55, adjusted_previous_reading: 55,
      original_current_reading: 70, adjusted_current_reading: 72,
      reason: 'Manager chỉnh chỉ số trước khi phát hành hóa đơn',
      created_by: manager.uid,
    }, ['created_at']),
  ]);
  assert.equal(correctedReading.status, 200, await correctedReading.text(),
    'Manager with utilityReadings permission can correct the latest confirmed reading with an immutable audit');
  assert.equal((await read(owner, `UtilityReadingAdjustments/${correctedAdjustmentId}`)).status, 200);
  const invalidLockAdvance = await commit(manager, [
    create(`UtilityReadings/${owner.uid}_room_209903_ELECTRICITY`, {
      ...managerReading,
      billing_period: '03/2099', period_month: '03',
      period_start: new Date('2099-03-01T00:00:00Z'),
      previous_reading: 70, current_reading: 80,
      previous_reading_id: readingId,
    }, ['recorded_at', 'confirmed_at']),
    update(`UtilityReadingLocks/${owner.uid}_room_ELECTRICITY`, {
      current_reading_id: `${owner.uid}_room_209903_ELECTRICITY`,
    }, ['updated_at']),
  ]);
  const invalidLockBody = await invalidLockAdvance.text();
  assert.notEqual(invalidLockAdvance.status, 200,
    `Manager must not advance the lock from a stale previous reading: ${invalidLockBody}`);
  assert.match(invalidLockBody, /PERMISSION_DENIED|permission/i,
    'The stale lock transition must fail authorization');
  const outOfScopeReading = await commit(manager, [
    create(`UtilityReadings/${owner.uid}_room3_209901_ELECTRICITY`, {
      ...managerReading,
      room_id: `${owner.uid}_room3`,
      property_id: `${owner.uid}_house3`,
    }, ['recorded_at', 'confirmed_at']),
    create(`UtilityReadingLocks/${owner.uid}_room3_ELECTRICITY`, {
      owner_id: owner.uid, property_id: `${owner.uid}_house3`,
      room_id: `${owner.uid}_room3`, utility_type: 'ELECTRICITY',
      current_reading_id: `${owner.uid}_room3_209901_ELECTRICITY`,
    }, ['updated_at']),
  ]);
  assert.equal(outOfScopeReading.status, 403);
  const forgedUtilityActor = await commit(manager, [update(
    `UtilityReadingLocks/${owner.uid}_room_ELECTRICITY`,
    { owner_id: manager.uid },
  )]);
  assert.equal(forgedUtilityActor.status, 403);
  assert.equal((await read(manager, `Invoices/${outsider.uid}_invoice`)).status, 403);
  assert.equal((await read(manager, 'PaymentTransactions/foreign-payment')).status, 403);
  assert.equal((await read(manager, 'Properties/missing')).status, 403);
  assert.equal((await read(manager, `Properties/${outsider.uid}_house`)).status, 403);
  assert.equal((await read(manager, `ManagerInvitations/${code}`)).status, 403);
  const profileUpdate = await commit(manager, [
    update(`ManagerAssignments/${manager.uid}`, {
      full_name: 'Updated Manager', phone_number: '0911222333',
    }, ['updated_at']),
    update(`Users/${manager.uid}`, {
      full_name: 'Updated Manager', phone_number: '0911222333',
    }, ['updated_at']),
  ]);
  assert.equal(profileUpdate.status, 200, await profileUpdate.text());
  assert.equal((await read(manager, `Users/${manager.uid}`)).status, 200);
  assert.equal((await commit(manager, [update(`ManagerAssignments/${manager.uid}`, {
    permissions: ['revenue'],
  }, ['updated_at'])])).status, 403);
  assert.equal((await commit(manager, [update(`ManagerAssignments/${manager.uid}`, {
    status: 'SUSPENDED',
  }, ['updated_at'])])).status, 403);

  const removedNewPermissions = await commit(owner, [update(
    `ManagerAssignments/${manager.uid}`,
    { permissions: ['rooms', 'tenants', 'contracts', 'bills', 'maintenance'] },
    ['updated_at'],
  )]);
  assert.equal(removedNewPermissions.status, 200, await removedNewPermissions.text());
  assert.equal((await read(manager, `Services/${assignedServiceId}`)).status, 200,
    'Bills permission permits reading invoice service catalog for assigned properties');
  assert.equal((await read(manager, `Services/${assignedRoomServiceId}`)).status, 200,
    'Bills permission reads room-scoped service metadata when its whole property scope is assigned');
  assert.equal((await read(manager, `Services/${legacyAssignedRoomServiceId}`)).status, 200,
    'Legacy room-scoped service without billing_property_ids remains readable when all rooms are assigned');
  assert.equal((await read(manager, `Services/${crossScopeRoomServiceId}`)).status, 403,
    'Bills permission cannot read a room-scoped service that also covers an unassigned property');
  assert.equal((await read(manager, `AppliedServices/${legacyApplicationId}`)).status, 200,
    'Legacy AppliedServices without owner_id remains readable in the assigned property');
  assert.equal((await commit(owner, [update(
    `ManagerAssignments/${manager.uid}`,
    { permissions: ['rooms', 'maintenance', 'utilityReadings'] }, ['updated_at'],
  )])).status, 200);
  assert.equal((await read(manager, `Services/${assignedServiceId}`)).status, 403,
    'Service catalog reads remain denied when Manager has neither bills nor services');
  assert.equal((await read(manager, `Services/${legacyAssignedRoomServiceId}`)).status, 403,
    'Legacy room-scoped service metadata is denied after bills permission is removed');
  assert.equal((await commit(owner, [update(
    `ManagerAssignments/${manager.uid}`,
    { permissions: ['rooms', 'tenants', 'contracts', 'bills', 'maintenance'] }, ['updated_at'],
  )])).status, 200);
  assert.equal((await commit(manager, [update(`Services/${assignedServiceId}`, {
    service_name: 'Cannot manage service without services permission',
  })])).status, 403);
  assert.equal(
    (await read(manager, 'UtilityReadings/assigned-property-reading')).status,
    200,
    'Bills permission may read assigned utility snapshots to prepare an invoice',
  );
  assert.equal(
    (await commit(manager, [update(
      'UtilityReadings/assigned-property-reading',
      { current_reading: 999 },
    )])).status,
    403,
    'Bills permission does not grant utility-reading writes',
  );
  const billsOnlyAdjustment = await commit(manager, [
    update(`UtilityReadings/${correctedReadingId}`, {
      current_reading: 73,
      adjustment_revision: 2,
      last_adjustment_id: `${correctedReadingId}_edit_000002`,
    }),
    create(`UtilityReadingAdjustments/${correctedReadingId}_edit_000002`, {
      adjustment_id: `${correctedReadingId}_edit_000002`,
      target_reading_id: correctedReadingId,
      room_id: `${owner.uid}_room`, property_id: `${owner.uid}_house`,
      utility_type: 'ELECTRICITY', billing_period: '02/2099',
      source_reading_id: readingId,
      original_previous_reading: 55, adjusted_previous_reading: 55,
      original_current_reading: 72, adjusted_current_reading: 73,
      reason: 'Manager without meter-write permission', created_by: manager.uid,
    }, ['created_at']),
  ]);
  assert.equal(billsOnlyAdjustment.status, 403,
    'Bills permission alone must not allow changing confirmed utility readings');
  const revokedServiceUpdate = await commit(manager, [update(
    `Services/${managerServiceId}`,
    { service_name: 'Changed without permission', updated_by: manager.uid },
    ['updated_at'],
  )]);
  assert.equal(revokedServiceUpdate.status, 403);
  assert.equal((await commit(owner, [update(
    `ManagerAssignments/${manager.uid}`, { permissions: ['services'] }, ['updated_at'],
  )])).status, 200);
  assert.equal((await read(manager, `Services/${assignedServiceId}`)).status, 200);
  assert.equal((await read(manager, 'UtilityReadings/assigned-property-reading')).status, 403);
  const revokedUtilityId = `${owner.uid}_room_209902_WATER`;
  const revokedUtilityWrite = await commit(manager, [
    create(`UtilityReadings/${revokedUtilityId}`, {
      ...managerReading, utility_type: 'WATER', unit: 'm³',
      billing_period: '02/2099', period_month: '02',
      previous_reading: 0, current_reading: 1,
    }, ['recorded_at', 'confirmed_at']),
    create(`UtilityReadingLocks/${owner.uid}_room_WATER`, {
      owner_id: owner.uid, property_id: `${owner.uid}_house`, room_id: `${owner.uid}_room`,
      utility_type: 'WATER', current_reading_id: revokedUtilityId,
    }, ['updated_at']),
  ]);
  assert.equal(revokedUtilityWrite.status, 403);
  assert.equal((await commit(owner, [update(
    `ManagerAssignments/${manager.uid}`, { permissions: ['utilityReadings'] }, ['updated_at'],
  )])).status, 200);
  assert.equal((await read(manager, `Services/${assignedServiceId}`)).status, 403);
  assert.equal((await read(manager, 'UtilityReadings/assigned-property-reading')).status, 200);
  const issuedReadingInvoiceId = `${owner.uid}_room_209902`;
  await db.doc(`Invoices/${issuedReadingInvoiceId}`).set({
    owner_id: owner.uid, property_id: `${owner.uid}_house`,
    room_id: `${owner.uid}_room`, billing_period: '02/2099',
  });
  const issuedReadingCorrectionId = `${correctedReadingId}_edit_000002`;
  const issuedReadingCorrection = await commit(manager, [
    update(`UtilityReadings/${correctedReadingId}`, {
      current_reading: 75,
      adjustment_revision: 2,
      last_adjustment_id: issuedReadingCorrectionId,
    }),
    create(`UtilityReadingAdjustments/${issuedReadingCorrectionId}`, {
      adjustment_id: issuedReadingCorrectionId,
      target_reading_id: correctedReadingId,
      room_id: `${owner.uid}_room`, property_id: `${owner.uid}_house`,
      utility_type: 'ELECTRICITY', billing_period: '02/2099',
      source_reading_id: readingId,
      original_previous_reading: 55, adjusted_previous_reading: 55,
      original_current_reading: 72, adjusted_current_reading: 75,
      reason: 'Bị chặn sau khi phát hành hóa đơn', created_by: manager.uid,
    }, ['created_at']),
  ]);
  assert.equal(issuedReadingCorrection.status, 403,
    'Even with utilityReadings permission, a reading used by an issued invoice is immutable');
  assert.equal((await commit(manager, [create(
    `Services/${afterRevokeServiceId}`, managerService,
    ['created_at', 'updated_at'],
  )])).status, 403);

  const replay = await commit(manager, [update(`ManagerInvitations/${code}`, {
    status: 'USED', manager_uid: manager.uid,
  }, ['used_at', 'updated_at'])]);
  assert.equal(replay.status, 403);

  const suspended = await commit(owner, [update(`ManagerAssignments/${manager.uid}`, {
    status: 'SUSPENDED',
  }, ['updated_at'])]);
  assert.equal(suspended.status, 200, await suspended.text());
  assert.equal((await read(manager, `Properties/${owner.uid}_house`)).status, 403);
  assert.equal((await read(manager, `Contracts/${owner.uid}_contract`)).status, 403);
  assert.equal((await read(manager, 'Tenants/tenant-profile')).status, 403);
  assert.equal((await read(manager, `Invoices/${owner.uid}_invoice`)).status, 403);
  const revokedAssignment = await commit(owner, [update(
    `ManagerAssignments/${manager.uid}`, { status: 'REVOKED' }, ['updated_at'],
  )]);
  assert.equal(revokedAssignment.status, 200, await revokedAssignment.text());
  assert.equal((await read(manager, `Properties/${owner.uid}_house`)).status, 403,
    'A revoked assignment must not retain access to its former property');
});
