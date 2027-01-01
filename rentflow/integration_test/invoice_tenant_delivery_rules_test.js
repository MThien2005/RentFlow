'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const requireFunctions = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = requireFunctions('firebase-admin/app');
const { getAuth } = requireFunctions('firebase-admin/auth');
const { getFirestore, Timestamp } = requireFunctions('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the Tenant Invoice Auth and Firestore emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const str = value => ({ stringValue: value });
const queryValue = value => value === null ? { nullValue: null } : str(value);
const int = value => ({ integerValue: String(value) });
const stamp = value => ({ timestampValue: value.toISOString() });
const name = path => `${root}/${path}`;
const headers = user => ({
  'Content-Type': 'application/json',
  ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
});
const read = (user, path) => fetch(`${url}/${path}`, { headers: headers(user) });
const runQuery = (user, collection, conditions) => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user),
  body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: collection }],
    where: { compositeFilter: { op: 'AND', filters: conditions.map(([field, value]) => ({
      fieldFilter: { field: { fieldPath: field }, op: Array.isArray(value) ? 'IN' : 'EQUAL',
        value: Array.isArray(value) ? { arrayValue: { values: value.map(queryValue) } } : queryValue(value) },
    })) } },
  } }),
});
const runUnfilteredQuery = (user, collection) => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user),
  body: JSON.stringify({ structuredQuery: { from: [{ collectionId: collection }] } }),
});

function encode(value) {
  if (typeof value === 'string') return str(value);
  if (typeof value === 'number') return int(value);
  if (value instanceof Date) return stamp(value);
  if (value === null) return { nullValue: null };
  if (typeof value === 'object') {
    return { mapValue: { fields: Object.fromEntries(
      Object.entries(value).map(([key, item]) => [key, encode(item)]),
    ) } };
  }
  throw new TypeError(`Unsupported fixture value: ${typeof value}`);
}
const encodeFields = data => Object.fromEntries(
  Object.entries(data).map(([key, value]) => [key, encode(value)]),
);
const create = (path, data) => ({
  update: { name: name(path), fields: encodeFields(data) },
  currentDocument: { exists: false },
});
const update = (path, data) => ({
  update: { name: name(path), fields: encodeFields(data) },
  updateMask: { fieldPaths: Object.keys(data) },
  currentDocument: { exists: true },
});
const remove = path => ({ delete: name(path), currentDocument: { exists: true } });
const commit = (user, writes) => fetch(`${url}:commit`, {
  method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
});

async function account(email, role, { separateIds = false } = {}) {
  const password = 'Tenant-invoice-read-test-password-42!';
  email = `${email.slice(0, email.indexOf('@'))}-${Date.now()}-${Math.random().toString(16).slice(2, 6)}@example.invalid`;
  const record = await auth.createUser({ email, password, emailVerified: true });
  const userDocumentId = separateIds ? `user-${record.uid}` : record.uid;
  const userId = separateIds ? `account-${record.uid}` : record.uid;
  await db.doc(`Users/${userDocumentId}`).set({
    user_id: userId, firebase_uid: record.uid, email, full_name: 'Invoice Rules Test',
    phone_number: role === 'TENANT' ? '0901234567' : '', role,
    account_status: 'ACTIVE',
  });
  await db.doc(`AuthUidMappings/${record.uid}`).set({
    user_document_id: userDocumentId, user_id: userId,
  });
  const response = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }) },
  );
  assert.equal(response.status, 200);
  return {
    uid: record.uid, userDocumentId, userId,
    token: (await response.json()).idToken,
  };
}

async function seedOwnerRoom(owner, index) {
  const propertyId = `tenant-invoice-home-${index}`;
  const roomId = `tenant-invoice-room-${index}`;
  await db.doc(`Properties/${propertyId}`).set({ owner_id: owner.uid });
  await db.doc(`Rooms/${roomId}`).set({ property_id: propertyId });
  return { propertyId, roomId };
}

async function seedProfile({ id, tenant, owner, room, contractId, linked = true }) {
  await db.doc(`Tenants/${id}`).set({
    tenant_id: id, owner_id: owner.uid,
    user_id: linked ? tenant.userDocumentId : null,
    link_status: linked ? 'LINKED' : 'UNLINKED',
    full_name: `Tenant ${id}`, phone_number: '0901234567',
    phone_index_hash: 'a'.repeat(64), created_for_contract_id: contractId,
    email: '', identity_info: {},
  });
  await db.doc(`Contracts/${contractId}`).set({
    owner_id: owner.uid, property_id: room.propertyId, room_id: room.roomId,
    tenant_id: id, representative_tenant_id: id, contract_status: 'ACTIVE',
  });
}

async function seedInvoice({ id, profileId, tenantUserDocumentId = tenant.userDocumentId, owner, room, contractId, total, period = '12/2026', ownerSnapshot, propertySnapshot }) {
  const periodStart = new Date('2026-12-01T00:00:00.000Z');
  const data = {
    invoice_id: id, room_id: room.roomId, contract_id: contractId,
    tenant_id: profileId, tenant_user_id: tenantUserDocumentId,
    owner_id: owner.uid, property_id: room.propertyId,
    property_name: `Property ${room.propertyId}`, room_code: room.roomId,
    billing_period: period,
    period_start: Timestamp.fromDate(periodStart),
    period_end: Timestamp.fromDate(new Date('2026-12-31T00:00:00.000Z')),
    total_amount: total, created_by: owner.uid,
    created_at: Timestamp.fromDate(periodStart),
    due_date: Timestamp.fromDate(new Date('2027-01-05T00:00:00.000Z')),
    invoice_status: 'UNPAID',
  };
  if (ownerSnapshot !== undefined) data.owner_id = ownerSnapshot;
  if (propertySnapshot !== undefined) data.property_id = propertySnapshot;
  await db.doc(`Invoices/${id}`).set(data);
  await db.doc(`InvoiceDetails/${id}_0`).set({
    invoice_detail_id: `${id}_0`, invoice_id: id,
    contract_id: contractId, tenant_id: profileId,
    tenant_user_id: tenantUserDocumentId, owner_id: owner.uid,
    property_id: room.propertyId, billing_period: period,
    fee_type: 'RENT', description: 'Tiền thuê phòng',
    quantity: 1, unit_price: total, amount: total,
  });
  return data;
}

const roomA = 'tenant-invoice-room-1';
let ownerA, ownerB, otherTenant, tenant, manager;
let profileA, profileB, legacyProfile, invoiceA, invoiceB, legacyInvoice, wrongAccountInvoice;
let contractA, contractB, legacyContract;
before(async () => {
  ownerA = await account('tenant-invoice-owner-a@example.invalid', 'OWNER');
  ownerB = await account('tenant-invoice-owner-b@example.invalid', 'OWNER');
  tenant = await account('tenant-invoice-tenant@example.invalid', 'TENANT', { separateIds: true });
  otherTenant = await account('tenant-invoice-other@example.invalid', 'TENANT');
  manager = await account('tenant-invoice-manager@example.invalid', 'MANAGER');
  const room1 = await seedOwnerRoom(ownerA, 1);
  const room2 = await seedOwnerRoom(ownerB, 2);
  const otherRoom = await seedOwnerRoom(ownerB, 3);
  const legacyRoom = await seedOwnerRoom(ownerA, 4);
  profileA = 'tenant-invoice-profile-a';
  profileB = 'tenant-invoice-profile-b';
  legacyProfile = tenant.uid;
  const otherProfile = 'tenant-invoice-other-profile';
  contractA = 'tenant-invoice-contract-a';
  contractB = 'tenant-invoice-contract-b';
  legacyContract = 'tenant-invoice-legacy-contract';
  await seedProfile({ id: profileA, tenant, owner: ownerA, room: room1, contractId: contractA });
  await seedProfile({ id: profileB, tenant, owner: ownerB, room: room2, contractId: contractB });
  await seedProfile({ id: legacyProfile, tenant, owner: ownerA, room: legacyRoom, contractId: legacyContract });
  await seedProfile({ id: otherProfile, tenant: otherTenant, owner: ownerB, room: otherRoom, contractId: 'tenant-invoice-other-contract' });
  invoiceA = 'tenant-invoice-a';
  invoiceB = 'tenant-invoice-b';
  legacyInvoice = 'tenant-invoice-legacy';
  const otherInvoice = 'tenant-invoice-other';
  const formerlyUnlinkedProfile = 'tenant-invoice-formerly-unlinked-profile';
  const formerlyUnlinkedContract = 'tenant-invoice-formerly-unlinked-contract';
  const formerlyUnlinkedInvoice = 'tenant-invoice-formerly-unlinked';
  const formerlyUnlinkedRoom = await seedOwnerRoom(ownerA, 6);
  await seedProfile({ id: formerlyUnlinkedProfile, tenant, owner: ownerA,
    room: formerlyUnlinkedRoom, contractId: formerlyUnlinkedContract });
  await seedInvoice({ id: invoiceA, profileId: profileA, owner: ownerA, room: room1, contractId: contractA, total: 1230000 });
  await seedInvoice({ id: invoiceB, profileId: profileB, owner: ownerB, room: room2, contractId: contractB, total: 257000 });
  wrongAccountInvoice = 'tenant-invoice-wrong-linked-account';
  await seedInvoice({ id: wrongAccountInvoice, profileId: profileA,
    tenantUserDocumentId: otherTenant.userDocumentId, owner: ownerA, room: room1,
    contractId: contractA, total: 777000 });
  await db.doc(`PaymentTransactions/${invoiceA}_payment`).set({
    transaction_id: `${invoiceA}_payment`, invoice_id: invoiceA,
    contract_id: contractA, tenant_id: profileA,
    tenant_user_id: tenant.userDocumentId, owner_id: ownerA.uid,
    property_id: room1.propertyId, room_id: room1.roomId,
    billing_period: '12/2026', amount: 1000,
  });
  await seedInvoice({ id: legacyInvoice, profileId: legacyProfile, owner: ownerA, room: legacyRoom, contractId: legacyContract, total: 999999 });
  await seedInvoice({ id: otherInvoice, profileId: otherProfile, tenantUserDocumentId: otherTenant.userDocumentId, owner: ownerB, room: otherRoom, contractId: 'tenant-invoice-other-contract', total: 888888 });
  await seedInvoice({ id: formerlyUnlinkedInvoice, profileId: formerlyUnlinkedProfile,
    tenantUserDocumentId: null, owner: ownerA, room: formerlyUnlinkedRoom,
    contractId: formerlyUnlinkedContract, total: 555000 });
  await db.doc(`PaymentTransactions/${formerlyUnlinkedInvoice}_payment`).set({
    transaction_id: `${formerlyUnlinkedInvoice}_payment`, invoice_id: formerlyUnlinkedInvoice,
    contract_id: formerlyUnlinkedContract, tenant_id: formerlyUnlinkedProfile,
    tenant_user_id: null, owner_id: ownerA.uid,
    property_id: formerlyUnlinkedRoom.propertyId, room_id: formerlyUnlinkedRoom.roomId,
    billing_period: '12/2026', amount: 1000,
  });
  await db.doc(`Tenants/${formerlyUnlinkedProfile}`).update({
    user_id: tenant.userDocumentId, link_status: 'LINKED',
  });
});
after(async () => deleteApp(app));

test('linked Tenant reads all own profiles and invoices across Owners', async () => {
  assert.equal((await read(tenant, `Invoices/${invoiceA}`)).status, 200);
  assert.equal((await read(tenant, `InvoiceDetails/${invoiceA}_0`)).status, 200);
  assert.equal((await read(tenant, `Invoices/${invoiceB}`)).status, 200);
  assert.equal((await read(tenant, `InvoiceDetails/${invoiceB}_0`)).status, 200);
  const accountQuery = await runQuery(tenant, 'Invoices', [['tenant_user_id', tenant.userDocumentId]]);
  const profileQuery = await runQuery(tenant, 'Invoices', [['tenant_id', profileA]]);
  const visibleStatuses = ['UNPAID', 'PARTIALLY_PAID', 'PAID'];
  const linkedQuery = await runQuery(tenant, 'Invoices', [['tenant_id', profileA], ['owner_id', ownerA.uid],
    ['tenant_user_id', tenant.userDocumentId], ['invoice_status', visibleStatuses]]);
  const legacyQuery = await runQuery(tenant, 'Invoices', [['tenant_id', profileA], ['owner_id', ownerA.uid],
    ['tenant_user_id', null], ['invoice_status', visibleStatuses]]);
  assert.equal(accountQuery.status, 403);
  assert.equal(profileQuery.status, 403);
  assert.equal(linkedQuery.status, 200, await linkedQuery.clone().text());
  assert.equal(legacyQuery.status, 200, await legacyQuery.clone().text());
  const linkedRows = await linkedQuery.clone().json();
  assert.ok(linkedRows.some((row) => row.document?.name.endsWith(`/Invoices/${invoiceA}`)));
  assert.ok(!linkedRows.some((row) => row.document?.name.endsWith(`/Invoices/${wrongAccountInvoice}`)));
  assert.equal((await runQuery(tenant, 'Invoices', [['tenant_id', profileB], ['owner_id', ownerB.uid],
    ['tenant_user_id', tenant.userDocumentId], ['invoice_status', visibleStatuses]])).status, 200);
  assert.equal((await read(tenant, `InvoiceDetails/${invoiceA}_0`)).status, 200);
  assert.equal((await read(tenant, `PaymentTransactions/${invoiceA}_payment`)).status, 200);
  const paymentList = await runQuery(tenant, 'PaymentTransactions', [['invoice_id', invoiceA], ['tenant_id', profileA],
    ['owner_id', ownerA.uid], ['tenant_user_id', tenant.userDocumentId]]);
  assert.equal(paymentList.status, 200, await paymentList.clone().text());
  assert.equal((await read(tenant, `Properties/tenant-invoice-home-1`)).status, 403);
  assert.equal((await read(tenant, `Rooms/${roomA}`)).status, 403);
  assert.equal((await runUnfilteredQuery(tenant, 'Invoices')).status, 403);
  assert.equal((await read(tenant, `Invoices/tenant-invoice-formerly-unlinked`)).status, 200);
  assert.equal((await read(tenant, `InvoiceDetails/tenant-invoice-formerly-unlinked_0`)).status, 200);
  assert.equal((await read(tenant, 'PaymentTransactions/tenant-invoice-formerly-unlinked_payment')).status, 200);
  assert.equal((await runQuery(tenant, 'Invoices', [['tenant_id', 'tenant-invoice-formerly-unlinked-profile'],
    ['owner_id', ownerA.uid], ['tenant_user_id', tenant.userDocumentId],
    ['invoice_status', visibleStatuses]])).status, 200);
});

test('Tenant cannot read another account, unlinked legacy profile, or forged invoice snapshots', async () => {
  assert.equal((await read(tenant, `Invoices/${wrongAccountInvoice}`)).status, 403);
  const accountScopedQuery = await runQuery(tenant, 'Invoices', [['tenant_id', profileA], ['owner_id', ownerA.uid],
    ['tenant_user_id', tenant.userDocumentId], ['invoice_status', ['UNPAID', 'PARTIALLY_PAID', 'PAID']]]);
  assert.equal(accountScopedQuery.status, 200, await accountScopedQuery.clone().text());
  assert.ok(!(await accountScopedQuery.clone().json()).some((row) =>
    row.document?.name.endsWith(`/Invoices/${wrongAccountInvoice}`)));
  assert.equal((await read(tenant, 'Invoices/tenant-invoice-other')).status, 403);
  assert.equal((await read(tenant, 'InvoiceDetails/tenant-invoice-other_0')).status, 403);
  assert.equal((await read(tenant, `Invoices/${legacyInvoice}`)).status, 403);
  assert.equal((await read(tenant, `InvoiceDetails/${legacyInvoice}_0`)).status, 403);

  const badOwnerId = 'tenant-invoice-bad-owner-snapshot';
  const badPropertyId = 'tenant-invoice-bad-property-snapshot';
  const room = await seedOwnerRoom(ownerA, 5);
  const contractId = 'tenant-invoice-contract-snapshot';
  const profileId = 'tenant-invoice-profile-snapshot';
  await seedProfile({ id: profileId, tenant, owner: ownerA, room, contractId });
  await seedInvoice({ id: badOwnerId, profileId, owner: ownerA, room, contractId, total: 100, ownerSnapshot: ownerB.uid });
  await seedInvoice({ id: badPropertyId, profileId, owner: ownerA, room, contractId, total: 100, propertySnapshot: 'forged-property' });
  assert.equal((await read(tenant, `Invoices/${badOwnerId}`)).status, 403);
  assert.equal((await read(tenant, `Invoices/${badPropertyId}`)).status, 403);
});

test('Owner scope remains intact; Tenant, Manager and unrelated Owner cannot cross accounts', async () => {
  assert.equal((await read(ownerA, `Invoices/${invoiceA}`)).status, 200);
  assert.equal((await read(ownerA, `InvoiceDetails/${invoiceA}_0`)).status, 200);
  assert.equal((await read(ownerA, `Invoices/${invoiceB}`)).status, 403);
  assert.equal((await read(ownerB, `Invoices/${invoiceB}`)).status, 200);
  assert.equal((await read(ownerB, `Invoices/${invoiceA}`)).status, 403);
  for (const user of [otherTenant, manager]) {
    assert.equal((await read(user, `Invoices/${invoiceA}`)).status, 403);
    assert.equal((await read(user, `InvoiceDetails/${invoiceA}_0`)).status, 403);
    assert.equal((await runQuery(user, 'Invoices', [['tenant_id', profileA], ['owner_id', ownerA.uid],
      ['invoice_status', ['UNPAID', 'PARTIALLY_PAID', 'PAID']]])).status, 403);
  }
  assert.equal((await read(manager, `PaymentTransactions/${invoiceA}_payment`)).status, 403);
});

test('Tenant cannot create, mutate, pay, relink, or delete invoice data', async () => {
  const writes = [
    [create('Invoices/tenant-invoice-forged', {
      invoice_id: 'tenant-invoice-forged', tenant_id: profileA, total_amount: 1,
    }), 'invoice create'],
    [update(`Invoices/${invoiceA}`, { total_amount: 1 }), 'total update'],
    [update(`Invoices/${invoiceA}`, { tenant_id: 'tenant-invoice-other-profile' }), 'relink'],
    [update(`Invoices/${invoiceA}`, { invoice_status: 'PAID' }), 'self payment'],
    [create(`InvoiceDetails/${invoiceA}_forged`, {
      invoice_detail_id: `${invoiceA}_forged`, invoice_id: invoiceA,
      tenant_id: profileA, contract_id: contractA, billing_period: '12/2026', amount: 1,
    }), 'detail create'],
    [update(`InvoiceDetails/${invoiceA}_0`, { amount: 1 }), 'detail update'],
    [remove(`Invoices/${invoiceA}`), 'invoice delete'],
    [remove(`InvoiceDetails/${invoiceA}_0`), 'detail delete'],
  ];
  for (const [write, label] of writes) {
    assert.equal((await commit(tenant, [write])).status, 403, `${label}: expected denial`);
  }
});
