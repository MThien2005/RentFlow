'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const req = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = req('firebase-admin/app');
const { getAuth } = req('firebase-admin/auth');
const { getFirestore } = req('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the demo-rentflow Firestore and Auth emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const api = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const name = path => `${root}/${path}`;
const str = value => ({ stringValue: value });
const int = value => ({ integerValue: String(value) });
const nul = { nullValue: null };
const timestamp = value => ({ timestampValue: value.toISOString() });
const serverTime = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });

async function login(email, role) {
  const password = 'Emulator-only-pass-42!';
  const user = await auth.createUser({ email, password, emailVerified: true });
  await db.doc(`Users/${user.uid}`).set({
    user_id: user.uid, firebase_uid: user.uid, email, full_name: 'Test User',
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

function writeRequest(user, writes) {
  return fetch(`${api}:commit`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${user.token}` },
    body: JSON.stringify({ writes }),
  });
}

let owner;
let tenant;
let otherOwner;
let manager;
before(async () => {
  owner = await login('termination-owner@example.invalid', 'OWNER');
  tenant = await login('termination-tenant@example.invalid', 'TENANT');
  otherOwner = await login('termination-other@example.invalid', 'OWNER');
  manager = await login('termination-manager@example.invalid', 'MANAGER');
  await db.doc('Properties/p1').set({ owner_id: owner.uid, property_name: 'P1', property_status: 'ACTIVE' });
  await db.doc('Rooms/r1').set({
    property_id: 'p1', room_number: '101', area: 20, base_rent: 3000000,
    room_status: 'OCCUPIED', note: '', updated_at: new Date(),
  });
  await db.doc('Tenants/t1').set({
    tenant_id: 't1', owner_id: owner.uid, user_id: tenant.uid, link_status: 'LINKED',
    full_name: 'Tenant', phone_number: '0901234567', phone_index_hash: 'a'.repeat(64),
  });
  await db.doc('Contracts/c1').set({
    owner_id: owner.uid, property_id: 'p1', room_id: 'r1', tenant_id: 't1',
    representative_tenant_id: 't1', contract_status: 'ACTIVE',
    start_date: new Date(Date.now() - 86400000 * 20),
    move_in_date: new Date(Date.now() - 86400000 * 20),
    end_date: new Date(Date.now() + 86400000 * 365), move_out_date: null,
    monthly_rent: 3000000, deposit_amount: 1000000, note: '', created_by: owner.uid,
    created_at: new Date(), signed_at: new Date(), updated_at: new Date(),
  });
  await db.doc('ContractBillingSummaries/c1').set({
    contract_id: 'c1', owner_id: owner.uid, unpaid_invoice_count: 0, initialized: true,
    schema_version: 2, updated_at: new Date(), last_operation_type: 'MIGRATION',
    last_operation_id: 'seed', last_invoice_id: '',
  });
  await db.doc('ContractRoomLocks/r1').set({
    owner_id: owner.uid, property_id: 'p1', room_id: 'r1', contract_id: 'c1', updated_at: new Date(),
  });
  await db.doc('Rooms/r2').set({
    property_id: 'p1', room_number: '102', area: 20, base_rent: 3000000,
    room_status: 'OCCUPIED', note: '', updated_at: new Date(),
  });
  await db.doc('Contracts/c2').set({
    owner_id: owner.uid, property_id: 'p1', room_id: 'r2', tenant_id: 't1',
    representative_tenant_id: 't1', contract_status: 'ACTIVE',
    start_date: new Date(Date.now() - 86400000 * 20),
    move_in_date: new Date(Date.now() - 86400000 * 20),
    end_date: new Date(Date.now() + 86400000 * 365), move_out_date: null,
    monthly_rent: 3000000, deposit_amount: 1000000, note: '', created_by: owner.uid,
    created_at: new Date(), signed_at: new Date(), updated_at: new Date(),
  });
  await db.doc('ContractBillingSummaries/c2').set({
    contract_id: 'c2', owner_id: owner.uid, unpaid_invoice_count: 0, initialized: true,
    schema_version: 2, updated_at: new Date(), last_operation_type: 'MIGRATION',
    last_operation_id: 'seed', last_invoice_id: '',
  });
  await db.doc('ContractRoomLocks/r2').set({
    owner_id: owner.uid, property_id: 'p1', room_id: 'r2', contract_id: 'c2', updated_at: new Date(),
  });
});
after(async () => deleteApp(app));

function terminationWrites({ refund = 0, received = 0, deduction = 0, actor = owner.uid,
  deductionReason = '', contractId = 'c1', roomId = 'r1' } = {}) {
  const now = new Date();
  const id = `${contractId}_CONTRACT_TERMINATED`;
  return [
    {
      update: { name: name(`Contracts/${contractId}`), fields: {
        contract_status: str('ENDED'), move_out_date: timestamp(now),
        termination_reason: str('Thỏa thuận chấm dứt'), termination_note: str(''),
        terminated_by: str(actor), deposit_settlement: { mapValue: { fields: {
          deposit_received_amount: int(received), deduction_amount: int(deduction),
          deduction_reason: str(deductionReason), refund_amount: int(refund), refund_confirmed: { booleanValue: true },
          settlement_note: str(''), final_invoice_decision: str('NO_ADDITIONAL_INVOICE'),
          final_invoice_id: nul,
          confirmed_by: str(actor), confirmed_at: { timestampValue: now.toISOString() },
        } } }, updated_at: { timestampValue: now.toISOString() },
      } },
      updateMask: { fieldPaths: ['contract_status', 'move_out_date', 'termination_reason', 'termination_note',
        'terminated_by', 'deposit_settlement', 'terminated_at', 'updated_at'] },
      updateTransforms: [serverTime('terminated_at'), serverTime('updated_at'), serverTime('deposit_settlement.confirmed_at')],
      currentDocument: { exists: true },
    },
    {
      update: { name: name(`ContractBillingSummaries/${contractId}`), fields: {
        contract_id: str(contractId), owner_id: str(owner.uid), unpaid_invoice_count: int(0),
        initialized: { booleanValue: true }, schema_version: int(2),
        updated_at: { timestampValue: now.toISOString() },
        last_operation_type: str('CONTRACT_TERMINATED'),
        last_operation_id: str(contractId), last_invoice_id: str(''),
      } },
      updateMask: { fieldPaths: ['updated_at', 'last_operation_type', 'last_operation_id', 'last_invoice_id'] },
      updateTransforms: [serverTime('updated_at')], currentDocument: { exists: true },
    },
    {
      update: { name: name(`Rooms/${roomId}`), fields: { room_status: str('AVAILABLE'), updated_at: { timestampValue: now.toISOString() } } },
      updateMask: { fieldPaths: ['room_status', 'updated_at'] }, updateTransforms: [serverTime('updated_at')],
      currentDocument: { exists: true },
    },
    {
      update: { name: name(`ContractRoomLocks/${roomId}`), fields: { contract_id: { nullValue: null }, updated_at: { timestampValue: now.toISOString() } } },
      updateMask: { fieldPaths: ['contract_id', 'updated_at'] }, updateTransforms: [serverTime('updated_at')],
      currentDocument: { exists: true },
    },
    {
      update: { name: name(`Notifications/${id}`), fields: {
        notification_id: str(id), notification_type: str('CONTRACT_TERMINATED'),
        recipient_user_id: str(tenant.uid), recipient_role: str('TENANT'),
        owner_id: str(owner.uid), tenant_id: str('t1'), contract_id: str(contractId),
        title: str('Hợp đồng đã thanh lý'), body: str('Chủ nhà đã xác nhận thanh lý hợp đồng thuê của bạn.'),
        is_read: { booleanValue: false }, read_at: { nullValue: null }, created_at: { timestampValue: now.toISOString() },
      } }, currentDocument: { exists: false },
      updateTransforms: [serverTime('created_at')],
    },
  ];
}

test('hybrid Rules deny direct client termination so only the Backend transaction may perform it', async () => {
  const response = await writeRequest(owner, terminationWrites({
    refund: 400000, received: 500000, deduction: 100000,
    deductionReason: 'Khấu trừ đã thỏa thuận',
  }));
  assert.equal(response.status, 403, await response.text());
  assert.equal((await db.doc('Contracts/c1').get()).get('contract_status'), 'ACTIVE');
  assert.equal((await db.doc('Rooms/r1').get()).get('room_status'), 'OCCUPIED');
  assert.equal((await db.doc('ContractRoomLocks/r1').get()).get('contract_id'), 'c1');
  assert.equal((await db.doc('Notifications/c1_CONTRACT_TERMINATED').get()).exists, false);
  const directDelete = await writeRequest(owner, [{
    delete: name('Contracts/c1'), currentDocument: { exists: true },
  }]);
  assert.equal(directDelete.status, 403);
  assert.equal((await db.doc('Contracts/c1').get()).exists, true);
});

test('termination rejects forged settlement arithmetic and non-owner actors without partial writes', async () => {
  for (const [user, draft] of [
    [owner, { refund: 1, received: 0, deduction: 0 }],
    [owner, { received: 10, deduction: 11 }],
    [owner, { actor: otherOwner.uid }],
    [manager, {}],
    [tenant, {}],
  ]) {
    const response = await writeRequest(user, terminationWrites({
      ...draft, contractId: 'c2', roomId: 'r2',
    }));
    assert.equal(response.status, 403);
    assert.equal((await db.doc('Contracts/c2').get()).get('contract_status'), 'ACTIVE');
    assert.equal((await db.doc('Rooms/r2').get()).get('room_status'), 'OCCUPIED');
    assert.equal((await db.doc('ContractRoomLocks/r2').get()).get('contract_id'), 'c2');
  }
});

test('direct termination and forged zero summary are denied when an invoice is unpaid', async () => {
  await db.doc('Contracts/c3').set({
    owner_id: owner.uid, property_id: 'p1', room_id: 'r3', tenant_id: 't1',
    representative_tenant_id: 't1', contract_status: 'ACTIVE',
    start_date: new Date(Date.now() - 86400000 * 20),
    move_in_date: new Date(Date.now() - 86400000 * 20),
    end_date: new Date(Date.now() + 86400000 * 365), move_out_date: null,
    monthly_rent: 3000000, deposit_amount: 1000000, note: '', created_by: owner.uid,
    created_at: new Date(), signed_at: new Date(), updated_at: new Date(),
  });
  await db.doc('Rooms/r3').set({ property_id: 'p1', room_number: '103', area: 20,
    base_rent: 3000000, room_status: 'OCCUPIED', note: '', updated_at: new Date() });
  await db.doc('ContractRoomLocks/r3').set({ owner_id: owner.uid, property_id: 'p1',
    room_id: 'r3', contract_id: 'c3', updated_at: new Date() });
  await db.doc('ContractBillingSummaries/c3').set({
    contract_id: 'c3', owner_id: owner.uid, unpaid_invoice_count: 1, initialized: true,
    schema_version: 2, updated_at: new Date(), last_operation_type: 'MIGRATION',
    last_operation_id: 'seed', last_invoice_id: '',
  });
  await db.doc('Invoices/i3').set({ invoice_id: 'i3', contract_id: 'c3', owner_id: owner.uid,
    property_id: 'p1', room_id: 'r3', tenant_id: 't1', total_amount: 1200,
    paid_amount: 0, remaining_amount: 1200, invoice_status: 'UNPAID' });
  const blocked = await writeRequest(owner, terminationWrites({ contractId: 'c3', roomId: 'r3' }));
  assert.equal(blocked.status, 403);
  assert.equal((await db.doc('Contracts/c3').get()).get('contract_status'), 'ACTIVE');

  const forged = await writeRequest(owner, [
    ...terminationWrites({ contractId: 'c3', roomId: 'r3' }),
    { update: { name: name('ContractBillingSummaries/c3'), fields: {
      total_invoiced: int(0), total_paid: int(0), outstanding_amount: int(0),
      unpaid_invoice_count: int(0), updated_at: { timestampValue: new Date().toISOString() },
      last_operation_type: str('CONTRACT_TERMINATED'), last_operation_id: str('c3'),
      last_invoice_id: str(''),
    } }, updateMask: { fieldPaths: ['total_invoiced','total_paid','outstanding_amount',
      'unpaid_invoice_count','updated_at','last_operation_type','last_operation_id','last_invoice_id'] },
      updateTransforms: [serverTime('updated_at')], currentDocument: { exists: true } },
  ]);
  assert.equal(forged.status, 403);
  assert.equal((await db.doc('Contracts/c3').get()).get('contract_status'), 'ACTIVE');

  const replaySummary = await writeRequest(owner, [{
    update: { name: name('ContractBillingSummaries/c3'), fields: {
      contract_id: str('c3'), owner_id: str(owner.uid), total_invoiced: int(2400),
      total_paid: int(0), outstanding_amount: int(2400), unpaid_invoice_count: int(2),
      updated_at: { timestampValue: new Date().toISOString() },
      last_operation_type: str('INVOICE_ISSUED'), last_operation_id: str('i3'),
      last_invoice_id: str('i3'),
    } },
    updateMask: { fieldPaths: ['total_invoiced', 'outstanding_amount', 'unpaid_invoice_count',
      'updated_at', 'last_operation_type', 'last_operation_id', 'last_invoice_id'] },
    updateTransforms: [serverTime('updated_at')], currentDocument: { exists: true },
  }]);
  assert.equal(replaySummary.status, 403, 'existing invoice cannot be counted twice');
  assert.equal((await db.doc('ContractBillingSummaries/c3').get()).get('unpaid_invoice_count'), 1);
});

test('client cannot initialize a zero summary for an existing legacy contract', async () => {
  await db.doc('Rooms/r4').set({ property_id: 'p1', room_number: '104', area: 20,
    base_rent: 3000000, room_status: 'OCCUPIED', note: '', updated_at: new Date() });
  await db.doc('Contracts/c4').set({ owner_id: owner.uid, property_id: 'p1', room_id: 'r4',
    tenant_id: 't1', representative_tenant_id: 't1', contract_status: 'ACTIVE',
    start_date: new Date(Date.now() - 86400000), move_in_date: new Date(Date.now() - 86400000),
    end_date: new Date(Date.now() + 86400000 * 365), move_out_date: null,
    monthly_rent: 3000000, deposit_amount: 0, note: '', created_by: owner.uid,
    created_at: new Date(), signed_at: new Date(), updated_at: new Date() });
  const response = await writeRequest(owner, [{
    update: { name: name('ContractBillingSummaries/c4'), fields: {
      contract_id: str('c4'), owner_id: str(owner.uid), unpaid_invoice_count: int(0),
      initialized: { booleanValue: true }, schema_version: int(2),
      updated_at: { timestampValue: new Date().toISOString() },
      last_operation_type: str('CONTRACT_CREATED'), last_operation_id: str('c4'),
      last_invoice_id: str(''),
    } }, currentDocument: { exists: false },
      updateTransforms: [serverTime('updated_at')] },
  ]);
  assert.equal(response.status, 403);
  assert.equal((await db.doc('ContractBillingSummaries/c4').get()).exists, false);
});

test('another owner cannot repeat or alter a completed termination', async () => {
  const response = await writeRequest(otherOwner, terminationWrites({ actor: otherOwner.uid }));
  assert.equal(response.status, 403);
});

