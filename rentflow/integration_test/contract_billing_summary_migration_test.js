'use strict';
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const req = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = req('firebase-admin/app');
const { getFirestore } = req('firebase-admin/firestore');
const { assertExecutionTarget, run } = require('../scripts/migrate_contract_billing_summaries');
if (!process.env.FIRESTORE_EMULATOR_HOST || process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require demo-rentflow Firestore Emulator.');
}
const app = initializeApp({ projectId: 'demo-rentflow', name: `billing-migration-${Date.now()}` });
const db = getFirestore(app);
const ids = ['migration-none', 'migration-unpaid', 'migration-partial', 'migration-paid', 'migration-invalid', 'migration-payment-invalid', 'migration-concurrent', 'migration-v1-summary'];

test('migration target guard requires an exact opt-in for Staging and Production', () => {
  const originalProject = process.env.GCLOUD_PROJECT;
  const originalEmulator = process.env.FIRESTORE_EMULATOR_HOST;
  try {
    delete process.env.FIRESTORE_EMULATOR_HOST;
    process.env.GCLOUD_PROJECT = 'rentflow-staging-2026';
    assert.throws(() => assertExecutionTarget(), /allow-staging/);
    assert.doesNotThrow(() => assertExecutionTarget({ allowStaging: true }));
    process.env.GCLOUD_PROJECT = 'rentflow-2026';
    assert.throws(() => assertExecutionTarget({ allowStaging: true }), /allow-production/);
    assert.doesNotThrow(() => assertExecutionTarget({ allowProduction: true }));
  } finally {
    process.env.GCLOUD_PROJECT = originalProject;
    if (originalEmulator === undefined) delete process.env.FIRESTORE_EMULATOR_HOST;
    else process.env.FIRESTORE_EMULATOR_HOST = originalEmulator;
  }
});

before(async () => {
  for (const id of ids) await db.doc(`Contracts/${id}`).set({ owner_id: 'o1', room_id: `room-${id}`, tenant_id: `tenant-${id}` });
  await db.doc('Invoices/invoice-unpaid').set({ invoice_id: 'invoice-unpaid', contract_id: 'migration-unpaid', owner_id: 'o1', property_id: 'property-migration-unpaid', room_id: 'room-migration-unpaid', tenant_id: 'tenant-migration-unpaid', billing_period: '12/2026', total_amount: 800, paid_amount: 0, remaining_amount: 800, invoice_status: 'UNPAID' });
  await db.doc('Invoices/invoice-partial').set({ invoice_id: 'invoice-partial', contract_id: 'migration-partial', owner_id: 'o1', property_id: 'property-migration-partial', room_id: 'room-migration-partial', tenant_id: 'tenant-migration-partial', billing_period: '12/2026', total_amount: 1000, paid_amount: 400, remaining_amount: 600, invoice_status: 'PARTIALLY_PAID' });
  await db.doc('PaymentTransactions/payment-partial').set({ transaction_id: 'payment-partial', invoice_id: 'invoice-partial', contract_id: 'migration-partial', owner_id: 'o1', property_id: 'property-migration-partial', room_id: 'room-migration-partial', tenant_id: 'tenant-migration-partial', billing_period: '12/2026', amount: 400, payment_method: 'CASH', transaction_status: 'SUCCESS', confirmed_by: 'o1' });
  await db.doc('Invoices/invoice-paid').set({ invoice_id: 'invoice-paid', contract_id: 'migration-paid', owner_id: 'o1', property_id: 'property-migration-paid', room_id: 'room-migration-paid', tenant_id: 'tenant-migration-paid', billing_period: '12/2026', total_amount: 500, paid_amount: 500, remaining_amount: 0, invoice_status: 'PAID' });
  await db.doc('PaymentTransactions/payment-paid').set({ transaction_id: 'payment-paid', invoice_id: 'invoice-paid', contract_id: 'migration-paid', owner_id: 'o1', property_id: 'property-migration-paid', room_id: 'room-migration-paid', tenant_id: 'tenant-migration-paid', billing_period: '12/2026', amount: 500, payment_method: 'CASH', transaction_status: 'SUCCESS', confirmed_by: 'o1' });
  await db.doc('Invoices/invoice-invalid').set({ invoice_id: 'invoice-invalid', contract_id: 'migration-invalid', owner_id: 'other-owner', room_id: 'wrong', tenant_id: 'wrong', total_amount: 100, invoice_status: 'UNPAID' });
  for (const id of ['migration-payment-invalid', 'migration-concurrent']) {
    await db.doc(`Contracts/${id}`).set({ owner_id: 'o1', room_id: `room-${id}`, tenant_id: `tenant-${id}` });
  }
  await db.doc('Contracts/migration-v1-summary').set({
    owner_id: 'o1', room_id: 'room-migration-v1-summary', tenant_id: 'tenant-migration-v1-summary',
  });
  await db.doc('ContractBillingSummaries/migration-v1-summary').set({
    contract_id: 'migration-v1-summary', owner_id: 'o1', total_invoiced: 0,
    total_paid: 0, outstanding_amount: 0, unpaid_invoice_count: 0,
    initialized: true, schema_version: 1, updated_at: new Date(),
    last_operation_type: 'MIGRATION', last_operation_id: 'old-migration', last_invoice_id: '',
  });
  await db.doc('Invoices/invoice-payment-invalid').set({
    invoice_id: 'invoice-payment-invalid', contract_id: 'migration-payment-invalid', owner_id: 'o1',
    property_id: 'property-migration-payment-invalid', room_id: 'room-migration-payment-invalid',
    tenant_id: 'tenant-migration-payment-invalid', billing_period: '01/2027',
    total_amount: 1000, paid_amount: 500, remaining_amount: 500, invoice_status: 'PARTIALLY_PAID',
  });
  await db.doc('PaymentTransactions/payment-payment-invalid').set({
    transaction_id: 'payment-payment-invalid', invoice_id: 'invoice-payment-invalid',
    contract_id: 'migration-payment-invalid', owner_id: 'o1', property_id: 'property-wrong',
    room_id: 'room-migration-payment-invalid', tenant_id: 'tenant-migration-payment-invalid',
    billing_period: '01/2027', amount: 500, payment_method: 'CASH',
    transaction_status: 'SUCCESS', confirmed_by: 'o1',
  });
});
after(async () => deleteApp(app));

test('dry-run computes no-invoice, unpaid, partial and paid histories without writes', async () => {
  const report = await run({ db, contractIds: ids.slice(0, 4), mode: 'dry-run' });
  assert.deepEqual(report.map(row => row.status), Array(4).fill('DRY_RUN_VALID'));
  assert.equal(report[0].outstanding, 0);
  assert.equal(report[1].unpaidCount, 1);
  assert.equal(report[2].totalPaid, 400);
  assert.equal(report[2].outstanding, 600);
  assert.equal(report[3].unpaidCount, 0);
  for (const id of ids.slice(0, 4)) assert.equal((await db.doc(`ContractBillingSummaries/${id}`).get()).exists, false);
});

test('apply is idempotent, records all aggregates, and safe rollback refuses after billing changes', async () => {
  const applied = await run({ db, contractIds: ids.slice(0, 4), mode: 'apply' });
  assert.deepEqual(applied.map(row => row.status), Array(4).fill('MIGRATED'));
  const rerun = await run({ db, contractIds: ids.slice(0, 4), mode: 'apply' });
  assert.deepEqual(rerun.map(row => row.status), Array(4).fill('MIGRATED'));
  const partial = (await db.doc('ContractBillingSummaries/migration-partial').get()).data();
  assert.equal(partial.unpaid_invoice_count, 1);
  assert.equal(partial.schema_version, 2);
  assert.equal(Object.hasOwn(partial, 'total_invoiced'), false);
  assert.equal(Object.hasOwn(partial, 'total_paid'), false);
  assert.equal(Object.hasOwn(partial, 'outstanding_amount'), false);
  assert.equal((await db.doc('ContractBillingMigrationLocks/migration-partial').get()).exists, false);
  await db.doc('Invoices/invoice-new-after-migration').set({ invoice_id: 'invoice-new-after-migration', contract_id: 'migration-none', owner_id: 'o1', room_id: 'room-migration-none', tenant_id: 'tenant-migration-none', total_amount: 1, invoice_status: 'UNPAID' });
  const rollback = await run({ db, contractIds: ['migration-none'], mode: 'rollback' });
  assert.equal(rollback[0].status, 'ROLLBACK_REFUSED_LOCK_RETAINED');
});

test('inconsistent legacy invoice is reported and migration lock stays closed', async () => {
  const report = await run({ db, contractIds: ['migration-invalid'], mode: 'apply' });
  assert.equal(report[0].status, 'BLOCKED_LOCK_RETAINED');
  assert.match(report[0].error, /inconsistent/);
  assert.equal((await db.doc('ContractBillingSummaries/migration-invalid').get()).exists, false);
  assert.equal((await db.doc('ContractBillingMigrationLocks/migration-invalid').get()).exists, true);
});

test('payment relationship mismatch is blocked and a concurrent admin lock prevents apply', async () => {
  const mismatch = await run({ db, contractIds: ['migration-payment-invalid'], mode: 'dry-run' });
  assert.equal(mismatch[0].status, 'BLOCKED');
  assert.match(mismatch[0].error, /payment relationship/);

  await db.doc('ContractBillingMigrationLocks/migration-concurrent').set({
    contract_id: 'migration-concurrent', owner_id: 'o1', migration_id: 'other-run',
  });
  await assert.rejects(
    run({ db, contractIds: ['migration-concurrent'], mode: 'apply' }),
    /billing migration lock already exists/,
  );
  assert.equal((await db.doc('ContractBillingSummaries/migration-concurrent').get()).exists, false);
});

test('schema v1 summary is reconciled and atomically converted to count-only v2', async () => {
  const report = await run({ db, contractIds: ['migration-v1-summary'], mode: 'apply' });
  assert.equal(report[0].status, 'MIGRATED');
  const summary = (await db.doc('ContractBillingSummaries/migration-v1-summary').get()).data();
  assert.equal(summary.schema_version, 2);
  assert.equal(summary.unpaid_invoice_count, 0);
  assert.equal(Object.hasOwn(summary, 'total_invoiced'), false);
  assert.equal(Object.hasOwn(summary, 'total_paid'), false);
  assert.equal(Object.hasOwn(summary, 'outstanding_amount'), false);
});
