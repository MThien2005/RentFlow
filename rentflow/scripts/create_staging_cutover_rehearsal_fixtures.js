'use strict';

// Creates two isolated synthetic Staging contracts for migration rollback
// rehearsal. Never touches existing contracts or Production.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore, Timestamp } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_CUTOVER_FIXTURE !== projectId) {
  throw new Error('Refusing fixture creation: explicitly target Firebase Staging only.');
}

const ownerId = 'YNNawrPtISdXrtgzPdlSe6Qebs23';
const tenantUserDocumentId = 'rfstg_tenant_user_01';
const fixtures = [
  { key: 'pre', roomId: 'rfstg_room_cutover_pre', contractId: 'rfstg_contract_cutover_pre', tenantId: 'rfstg_tenant_cutover_pre', sourceInvoiceId: 'rfstg_room_cutover_pre_202612', paymentId: 'rfstg_payment_cutover_pre' },
  { key: 'post', roomId: 'rfstg_room_cutover_post', contractId: 'rfstg_contract_cutover_post', tenantId: 'rfstg_tenant_cutover_post', sourceInvoiceId: 'rfstg_room_cutover_post_202612', paymentId: 'rfstg_payment_cutover_post' },
];

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const db = getFirestore(app);
  const property = await db.doc('Properties/rfstg_property_01').get();
  const tenantUser = await db.doc(`Users/${tenantUserDocumentId}`).get();
  if (!property.exists || property.data().owner_id !== ownerId ||
      !tenantUser.exists || tenantUser.data().role !== 'TENANT' || tenantUser.data().account_status !== 'ACTIVE') {
    throw new Error('Expected Staging property or active synthetic Tenant user is missing.');
  }
  const now = Timestamp.now();
  const start = Timestamp.fromDate(new Date('2026-01-01T00:00:00.000Z'));
  const end = Timestamp.fromDate(new Date('2027-12-31T23:59:59.000Z'));
  for (const fixture of fixtures) {
    const refs = [
      db.doc(`Rooms/${fixture.roomId}`),
      db.doc(`Contracts/${fixture.contractId}`),
      db.doc(`Tenants/${fixture.tenantId}`),
      db.doc(`Invoices/${fixture.sourceInvoiceId}`),
      db.doc(`InvoiceDetails/${fixture.sourceInvoiceId}_0`),
      db.doc(`PaymentTransactions/${fixture.paymentId}`),
      db.doc(`ContractRoomLocks/${fixture.roomId}`),
      db.doc(`ContractBillingSummaries/${fixture.contractId}`),
    ];
    const snapshots = await Promise.all(refs.map((ref) => ref.get()));
    if (snapshots.slice(0, 7).some((snapshot) => snapshot.exists) || snapshots[7].exists) {
      throw new Error(`Cutover fixture already exists or is partially created: ${fixture.key}`);
    }
    const batch = db.batch();
    batch.create(refs[0], {
      property_id: 'rfstg_property_01', room_number: fixture.key === 'pre' ? 'D04' : 'D05',
      room_status: 'OCCUPIED', base_rent: 6500000, area: 24, note: 'Synthetic cutover rehearsal',
      created_at: now, updated_at: now,
    });
    batch.create(refs[1], {
      contract_id: fixture.contractId, owner_id: ownerId, property_id: 'rfstg_property_01',
      room_id: fixture.roomId, tenant_id: fixture.tenantId, representative_tenant_id: fixture.tenantId,
      contract_status: 'ACTIVE', start_date: start, move_in_date: start, end_date: end,
      move_out_date: null, monthly_rent: 6500000, deposit_amount: 0,
      note: 'Synthetic cutover rehearsal', created_by: ownerId,
      signed_at: now, created_at: now, updated_at: now,
    });
    batch.create(refs[2], {
      tenant_id: fixture.tenantId, owner_id: ownerId, user_id: tenantUserDocumentId,
      link_status: 'LINKED', full_name: `Cutover rehearsal Tenant ${fixture.key.toUpperCase()}`,
      email: 'tenant.rfstg@rentflow.invalid', phone_number: '',
      created_for_contract_id: fixture.contractId,
    });
    batch.create(refs[3], {
      invoice_id: fixture.sourceInvoiceId, invoice_type: 'REGULAR', owner_id: ownerId,
      property_id: 'rfstg_property_01', room_id: fixture.roomId, tenant_id: fixture.tenantId,
      tenant_user_id: tenantUserDocumentId, contract_id: fixture.contractId,
      billing_period: '12/2026', issued_at: now, due_date: Timestamp.fromDate(new Date('2027-01-05T00:00:00.000Z')),
      total_amount: 6500000, paid_amount: 6500000, remaining_amount: 0, invoice_status: 'PAID',
      detail_ids: [`${fixture.sourceInvoiceId}_0`], detail_count: 1,
    });
    batch.create(refs[4], {
      invoice_detail_id: `${fixture.sourceInvoiceId}_0`, invoice_id: fixture.sourceInvoiceId,
      contract_id: fixture.contractId, owner_id: ownerId, property_id: 'rfstg_property_01',
      room_id: fixture.roomId, tenant_id: fixture.tenantId, tenant_user_id: tenantUserDocumentId,
      billing_period: '12/2026', fee_type: 'RENT', name: 'Tiền thuê', quantity: 1,
      unit_price: 6500000, amount: 6500000, created_at: now,
    });
    batch.create(refs[5], {
      transaction_id: fixture.paymentId, invoice_id: fixture.sourceInvoiceId,
      contract_id: fixture.contractId, owner_id: ownerId, property_id: 'rfstg_property_01',
      room_id: fixture.roomId, tenant_id: fixture.tenantId, billing_period: '12/2026',
      amount: 6500000, transaction_status: 'SUCCESS', payment_method: 'CASH',
      confirmed_by: ownerId, payment_time: now, created_at: now,
    });
    batch.create(refs[6], {
      owner_id: ownerId, property_id: 'rfstg_property_01', room_id: fixture.roomId,
      contract_id: fixture.contractId, updated_at: now,
    });
    await batch.commit();
  }
  process.stdout.write('Created two isolated synthetic migration rehearsal contracts; summaries intentionally absent.\n');
}

main().catch((error) => {
  process.stderr.write(`Cutover fixture creation failed: ${error.message}\n`);
  process.exitCode = 1;
});
