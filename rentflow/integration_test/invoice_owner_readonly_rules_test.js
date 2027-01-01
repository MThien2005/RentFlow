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
  throw new Error('Tests require the Owner Invoice Auth and Firestore emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const str = value => ({ stringValue: value });
const int = value => ({ integerValue: String(value) });
const stamp = value => ({ timestampValue: value.toISOString() });
const name = path => `${root}/${path}`;
const headers = user => ({
  'Content-Type': 'application/json',
  ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
});
const read = (user, path) => fetch(`${url}/${path}`, { headers: headers(user) });
const runQuery = (user, collection, field, value) => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user),
  body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: collection }],
    where: { fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: str(value) } },
  } }),
});
const runUnfilteredQuery = (user, collection) => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user),
  body: JSON.stringify({ structuredQuery: { from: [{ collectionId: collection }] } }),
});
const queryDocuments = async response => {
  assert.equal(response.status, 200);
  return (await response.json()).filter(row => row.document).map(row => row.document);
};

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

async function account(email, role = 'OWNER') {
  const password = 'Owner-invoice-read-test-password-42!';
  const user = await auth.createUser({ email, password, emailVerified: true });
  await db.doc(`Users/${user.uid}`).set({
    user_id: user.uid, firebase_uid: user.uid, email,
    full_name: 'Read-only Rules Test', phone_number: '', role,
    account_status: 'ACTIVE',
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

const roomId = 'readonly-invoice-room';
const propertyId = 'readonly-invoice-home';
const tenantId = 'readonly-invoice-tenant';
const invoiceId = `${roomId}_202612`;
const otherRoomId = 'readonly-other-room';
const otherPropertyId = 'readonly-other-home';
const otherInvoiceId = `${otherRoomId}_202612`;
const emptyRoomId = 'readonly-empty-room';
const emptyPropertyId = 'readonly-empty-home';

let owner, otherOwner, tenant, manager, emptyOwner;
before(async () => {
  owner = await account('invoice-read-owner@example.invalid');
  otherOwner = await account('invoice-read-other-owner@example.invalid');
  tenant = await account('invoice-read-tenant@example.invalid', 'TENANT');
  manager = await account('invoice-read-manager@example.invalid', 'MANAGER');
  emptyOwner = await account('invoice-read-empty-owner@example.invalid');
  await db.doc(`Properties/${propertyId}`).set({ owner_id: owner.uid, property_name: 'Owner Home' });
  await db.doc(`Properties/${otherPropertyId}`).set({ owner_id: otherOwner.uid, property_name: 'Other Home' });
  await db.doc(`Properties/${emptyPropertyId}`).set({ owner_id: emptyOwner.uid, property_name: 'Empty Home' });
  await db.doc(`Rooms/${roomId}`).set({ property_id: propertyId, room_number: 'A01' });
  await db.doc(`Rooms/${otherRoomId}`).set({ property_id: otherPropertyId, room_number: 'B01' });
  await db.doc(`Rooms/${emptyRoomId}`).set({ property_id: emptyPropertyId, room_number: 'C01' });
  await db.doc(`Tenants/${tenantId}`).set({
    tenant_id: tenantId, owner_id: owner.uid, full_name: 'Invoice Tenant',
  });

  const periodStart = new Date('2026-12-01T00:00:00.000Z');
  const periodEnd = new Date('2026-12-31T00:00:00.000Z');
  await db.doc(`Invoices/${invoiceId}`).set({
    invoice_id: invoiceId, room_id: roomId, contract_id: 'readonly-contract',
    tenant_id: tenantId, tenant_name: 'Invoice Tenant', billing_period: '12/2026',
    period_start: Timestamp.fromDate(periodStart), period_end: Timestamp.fromDate(periodEnd),
    total_amount: 1000000, created_by: owner.uid,
    due_date: Timestamp.fromDate(new Date('2027-01-05T00:00:00.000Z')),
    invoice_status: 'UNPAID',
  });
  await db.doc(`InvoiceDetails/${invoiceId}_0`).set({
    invoice_detail_id: `${invoiceId}_0`, invoice_id: invoiceId,
    contract_id: 'readonly-contract', tenant_id: tenantId,
    fee_type: 'RENT', amount: 1000000, quantity: 1, unit_price: 1000000,
  });
  await db.doc(`PaymentTransactions/${invoiceId}_payment`).set({
    transaction_id: `${invoiceId}_payment`, invoice_id: invoiceId,
    transaction_status: 'SUCCESS', amount: 1000000,
  });
  await db.doc(`Invoices/${otherInvoiceId}`).set({
    invoice_id: otherInvoiceId, room_id: otherRoomId,
    billing_period: '12/2026', total_amount: 2000000,
  });
  await db.doc(`InvoiceDetails/${otherInvoiceId}_0`).set({
    invoice_detail_id: `${otherInvoiceId}_0`, invoice_id: otherInvoiceId,
    amount: 2000000,
  });
  await db.doc(`PaymentTransactions/${otherInvoiceId}_payment`).set({
    transaction_id: `${otherInvoiceId}_payment`, invoice_id: otherInvoiceId,
    amount: 2000000,
  });
});
after(async () => deleteApp(app));

test('Owner reads own invoice, details and payments; an empty Owner query returns no rows', async () => {
  assert.equal((await read(owner, `Invoices/${invoiceId}`)).status, 200);
  assert.equal((await read(owner, `InvoiceDetails/${invoiceId}_0`)).status, 200);
  assert.equal((await read(owner, `PaymentTransactions/${invoiceId}_payment`)).status, 200);
  assert.equal((await queryDocuments(await runQuery(owner, 'Invoices', 'room_id', roomId))).length, 1);
  assert.equal((await queryDocuments(await runQuery(owner, 'InvoiceDetails', 'invoice_id', invoiceId))).length, 1);
  assert.equal((await queryDocuments(await runQuery(owner, 'PaymentTransactions', 'invoice_id', invoiceId))).length, 1);
  assert.equal((await queryDocuments(await runQuery(emptyOwner, 'Invoices', 'room_id', emptyRoomId))).length, 0);
  assert.equal((await runUnfilteredQuery(owner, 'Invoices')).status, 403);
  assert.equal((await runUnfilteredQuery(owner, 'InvoiceDetails')).status, 403);
  assert.equal((await runUnfilteredQuery(owner, 'PaymentTransactions')).status, 403);
});

test('Owner scope blocks another Owner, Tenant and Manager from invoice data', async () => {
  assert.equal((await read(otherOwner, `Invoices/${invoiceId}`)).status, 403);
  assert.equal((await read(otherOwner, `InvoiceDetails/${invoiceId}_0`)).status, 403);
  assert.equal((await read(otherOwner, `PaymentTransactions/${invoiceId}_payment`)).status, 403);
  assert.equal((await read(otherOwner, `Invoices/${otherInvoiceId}`)).status, 200);
  for (const user of [tenant, manager]) {
    assert.equal((await read(user, `Invoices/${invoiceId}`)).status, 403);
    assert.equal((await read(user, `InvoiceDetails/${invoiceId}_0`)).status, 403);
    assert.equal((await read(user, `PaymentTransactions/${invoiceId}_payment`)).status, 403);
    assert.equal((await runQuery(user, 'Invoices', 'room_id', roomId)).status, 403);
  }
  assert.equal((await runQuery(owner, 'Invoices', 'room_id', otherRoomId)).status, 403);
});

test('Owner invoice and payment data remain read-only', async () => {
  const nextInvoiceId = `${roomId}_202701`;
  const attempts = [
    [create(`Invoices/${nextInvoiceId}`, {
      invoice_id: nextInvoiceId, room_id: roomId, created_by: owner.uid,
    }), 'invoice create'],
    [create(`InvoiceDetails/${nextInvoiceId}_0`, {
      invoice_detail_id: `${nextInvoiceId}_0`, invoice_id: nextInvoiceId,
    }), 'detail create'],
    [create(`PaymentTransactions/${nextInvoiceId}_payment`, {
      transaction_id: `${nextInvoiceId}_payment`, invoice_id: invoiceId,
    }), 'payment create'],
    [update(`Invoices/${invoiceId}`, { total_amount: 1 }), 'invoice update'],
    [update(`InvoiceDetails/${invoiceId}_0`, { amount: 1 }), 'detail update'],
    [remove(`Invoices/${invoiceId}`), 'invoice delete'],
    [remove(`InvoiceDetails/${invoiceId}_0`), 'detail delete'],
    [remove(`PaymentTransactions/${invoiceId}_payment`), 'payment delete'],
  ];
  for (const [write, label] of attempts) {
    const response = await commit(owner, [write]);
    assert.equal(response.status, 403, `${label}: expected permission denied`);
  }
});
