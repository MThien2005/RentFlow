'use strict';

const crypto = require('node:crypto');
const { createRequire } = require('node:module');
const path = require('node:path');
const requireAdmin = createRequire(path.resolve('functions/package.json'));
const { getApps, initializeApp } = requireAdmin('firebase-admin/app');
const { getFirestore, FieldValue } = requireAdmin('firebase-admin/firestore');

function assertExecutionTarget({ allowProduction = false, allowStaging = false } = {}) {
  const emulator = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
  if (emulator && process.env.GCLOUD_PROJECT === 'demo-rentflow') return;
  if (!emulator && process.env.GCLOUD_PROJECT === 'rentflow-staging-2026' && allowStaging) return;
  if (!emulator && process.env.GCLOUD_PROJECT === 'rentflow-2026' && allowProduction) return;
  throw new Error(
    'Use demo-rentflow Emulator, or explicitly pass --allow-staging for rentflow-staging-2026, ' +
    'or --allow-production for rentflow-2026 after approved rollout planning.',
  );
}

function int(value, fallback = null) {
  if (value === undefined && fallback !== null) return fallback;
  return Number.isSafeInteger(value) ? value : null;
}

function buildSummary(contract, invoices, payments, contractId) {
  const ownerId = contract.owner_id;
  const roomId = contract.room_id;
  const tenantId = contract.tenant_id;
  if (![ownerId, roomId, tenantId].every(value => typeof value === 'string' && value.length > 0)) {
    return { error: 'contract missing owner_id, room_id or tenant_id' };
  }
  const paymentByInvoice = new Map();
  for (const payment of payments) {
    const item = payment.data();
    if (item.contract_id !== contractId || item.owner_id !== ownerId ||
        item.transaction_id !== payment.id || typeof item.invoice_id !== 'string' ||
        !Number.isSafeInteger(item.amount) || item.amount <= 0 ||
        item.transaction_status !== 'SUCCESS' || item.payment_method !== 'CASH' ||
        typeof item.confirmed_by !== 'string' || item.confirmed_by.length === 0) {
      return { error: `invalid payment document ${payment.id}` };
    }
    paymentByInvoice.set(item.invoice_id, (paymentByInvoice.get(item.invoice_id) || 0) + item.amount);
  }
  let totalInvoiced = 0;
  let totalPaid = 0;
  let outstanding = 0;
  let unpaidCount = 0;
  const seenInvoiceIds = new Set();
  const invoiceById = new Map();
  for (const snapshot of invoices) {
    const item = snapshot.data();
    const total = int(item.total_amount);
    const paid = int(item.paid_amount, 0);
    const remaining = int(item.remaining_amount, total);
    if (item.invoice_id !== snapshot.id || item.contract_id !== contractId || item.owner_id !== ownerId ||
        item.room_id !== roomId || item.tenant_id !== tenantId || total === null || paid === null ||
        remaining === null || total < 0 || paid < 0 || remaining < 0 || paid + remaining !== total ||
        seenInvoiceIds.has(snapshot.id)) {
      return { error: `invoice relationship or balance is inconsistent: ${snapshot.id}` };
    }
    const transactionPaid = paymentByInvoice.get(snapshot.id) || 0;
    if (transactionPaid !== paid) return { error: `payment sum mismatch for invoice ${snapshot.id}` };
    if (remaining > 0 && item.invoice_status !== 'UNPAID' && item.invoice_status !== 'PARTIALLY_PAID') {
      return { error: `invoice status conflicts with remaining balance: ${snapshot.id}` };
    }
    if (remaining === 0 && item.invoice_status !== 'PAID') {
      return { error: `invoice status conflicts with zero balance: ${snapshot.id}` };
    }
    seenInvoiceIds.add(snapshot.id);
    invoiceById.set(snapshot.id, item);
    totalInvoiced += total;
    totalPaid += paid;
    outstanding += remaining;
    if (remaining > 0) unpaidCount++;
  }
  for (const invoiceId of paymentByInvoice.keys()) {
    if (!seenInvoiceIds.has(invoiceId)) return { error: `orphan payment for invoice ${invoiceId}` };
  }
  for (const payment of payments) {
    const item = payment.data();
    const invoice = invoiceById.get(item.invoice_id);
    if (item.tenant_id !== invoice.tenant_id || item.room_id !== invoice.room_id ||
        item.property_id !== invoice.property_id || item.billing_period !== invoice.billing_period) {
      return { error: `payment relationship is inconsistent: ${payment.id}` };
    }
  }
  return {
    summary: {
      contract_id: contractId,
      owner_id: ownerId,
      unpaid_invoice_count: unpaidCount,
      initialized: true,
      schema_version: 2,
      updated_at: FieldValue.serverTimestamp(),
      last_operation_type: 'MIGRATION',
      last_operation_id: contractId,
      last_invoice_id: '',
    },
    totals: { totalInvoiced, totalPaid, outstanding, unpaidCount, invoiceCount: invoices.length },
  };
}

async function loadContractBilling(db, contractId) {
  const contractSnapshot = await db.collection('Contracts').doc(contractId).get();
  if (!contractSnapshot.exists) return { error: 'contract not found' };
  const contract = contractSnapshot.data();
  const [invoiceQuery, paymentQuery] = await Promise.all([
    db.collection('Invoices').where('contract_id', '==', contractId).get(),
    db.collection('PaymentTransactions').where('contract_id', '==', contractId).get(),
  ]);
  return buildSummary(contract, invoiceQuery.docs, paymentQuery.docs, contractId);
}

async function acquireLock(db, contractId, migrationId) {
  const contractRef = db.collection('Contracts').doc(contractId);
  const lockRef = db.collection('ContractBillingMigrationLocks').doc(contractId);
  await db.runTransaction(async tx => {
    const [contract, lock] = await Promise.all([tx.get(contractRef), tx.get(lockRef)]);
    if (!contract.exists) throw new Error(`contract not found: ${contractId}`);
    if (lock.exists) throw new Error(`billing migration lock already exists: ${contractId}`);
    tx.create(lockRef, {
      contract_id: contractId,
      owner_id: contract.get('owner_id'),
      migration_id: migrationId,
      acquired_at: FieldValue.serverTimestamp(),
    });
  });
  return { contractRef, lockRef };
}

async function migrateOne(db, contractId) {
  const migrationId = crypto.randomUUID();
  const { contractRef, lockRef } = await acquireLock(db, contractId, migrationId);
  const result = await loadContractBilling(db, contractId);
  if (result.error) return { contractId, status: 'BLOCKED_LOCK_RETAINED', error: result.error };
  const summaryRef = db.collection('ContractBillingSummaries').doc(contractId);
  try {
    await db.runTransaction(async tx => {
      const [contract, lock, existing] = await Promise.all([
        tx.get(contractRef), tx.get(lockRef), tx.get(summaryRef),
      ]);
      if (!lock.exists || lock.get('migration_id') !== migrationId || !contract.exists) {
        throw new Error('migration lock or contract changed');
      }
      if (existing.exists) {
        const current = existing.data();
        const matchesCurrentLedger = current.schema_version === 2
          ? current.unpaid_invoice_count === result.summary.unpaid_invoice_count
          : current.schema_version === 1 &&
            current.total_invoiced === result.totals.totalInvoiced &&
            current.total_paid === result.totals.totalPaid &&
            current.outstanding_amount === result.totals.outstanding &&
            current.unpaid_invoice_count === result.summary.unpaid_invoice_count;
        if (current.initialized === true && current.owner_id === result.summary.owner_id &&
            matchesCurrentLedger) {
          if (current.schema_version === 1) {
            tx.update(summaryRef, {
              total_invoiced: FieldValue.delete(),
              total_paid: FieldValue.delete(),
              outstanding_amount: FieldValue.delete(),
              schema_version: 2,
              migration_id: migrationId,
              migration_fingerprint: fingerprint(result.totals),
              updated_at: FieldValue.serverTimestamp(),
              last_operation_type: 'MIGRATION',
              last_operation_id: contractId,
              last_invoice_id: '',
            });
          }
          tx.delete(lockRef);
          return;
        }
        throw new Error('existing summary differs; manual reconciliation required');
      }
      tx.create(summaryRef, {
        ...result.summary,
        migration_id: migrationId,
        migration_fingerprint: fingerprint(result.totals),
      });
      tx.delete(lockRef);
    });
    return { contractId, status: 'MIGRATED', ...result.totals };
  } catch (error) {
    return { contractId, status: 'BLOCKED_LOCK_RETAINED', error: error.message };
  }
}

function fingerprint(totals) {
  return crypto.createHash('sha256').update(JSON.stringify(totals)).digest('hex');
}

async function rollbackOne(db, contractId) {
  const migrationId = crypto.randomUUID();
  const { lockRef } = await acquireLock(db, contractId, migrationId);
  const summaryRef = db.collection('ContractBillingSummaries').doc(contractId);
  try {
    const currentData = await loadContractBilling(db, contractId);
    if (currentData.error) throw new Error(currentData.error);
    await db.runTransaction(async tx => {
      const [lock, summary] = await Promise.all([tx.get(lockRef), tx.get(summaryRef)]);
      if (!lock.exists || lock.get('migration_id') !== migrationId || !summary.exists) {
        throw new Error('migration lock or summary missing');
      }
      const current = summary.data();
      if (current.schema_version !== 2 || current.last_operation_type !== 'MIGRATION' ||
          current.migration_fingerprint !== fingerprint(currentData.totals) ||
          current.owner_id !== currentData.summary.owner_id ||
          current.unpaid_invoice_count !== currentData.summary.unpaid_invoice_count) {
        throw new Error('billing activity followed migration; rollback refused');
      }
      tx.delete(summaryRef);
      tx.delete(lockRef);
    });
    return { contractId, status: 'ROLLED_BACK' };
  } catch (error) {
    return { contractId, status: 'ROLLBACK_REFUSED_LOCK_RETAINED', error: error.message };
  }
}

async function run({ db, contractIds, mode = 'dry-run', allowProduction = false, allowStaging = false }) {
  assertExecutionTarget({ allowProduction, allowStaging });
  const report = [];
  for (const contractId of contractIds) {
    if (!contractId || contractId.includes('/')) throw new Error('invalid contract id');
    if (mode === 'dry-run') {
      const result = await loadContractBilling(db, contractId);
      report.push(result.error ? { contractId, status: 'BLOCKED', error: result.error } :
        { contractId, status: 'DRY_RUN_VALID', ...result.totals });
    } else if (mode === 'apply') report.push(await migrateOne(db, contractId));
    else if (mode === 'rollback') report.push(await rollbackOne(db, contractId));
    else throw new Error(`unsupported mode: ${mode}`);
  }
  return report;
}

async function main() {
  const allowProduction = process.argv.includes('--allow-production');
  const allowStaging = process.argv.includes('--allow-staging');
  const mode = process.argv.includes('--apply') ? 'apply' :
    process.argv.includes('--rollback') ? 'rollback' : 'dry-run';
  assertExecutionTarget({ allowProduction, allowStaging });
  const contractIds = process.argv.slice(2).filter(value => !value.startsWith('--'));
  if (contractIds.length === 0) throw new Error('Usage: node scripts/migrate_contract_billing_summaries.js [--apply|--rollback] [--allow-staging|--allow-production] CONTRACT_ID...');
  const projectId = process.env.GCLOUD_PROJECT;
  const app = getApps()[0] || initializeApp({ projectId });
  const db = getFirestore(app);
  const report = await run({ db, contractIds, mode, allowProduction, allowStaging });
  process.stdout.write(`${JSON.stringify({ mode, report }, null, 2)}\n`);
  if (report.some(row => row.status.startsWith('BLOCKED') || row.status === 'BLOCKED')) process.exitCode = 2;
}

module.exports = { buildSummary, loadContractBilling, run, assertExecutionTarget };
if (require.main === module) main().catch(error => {
  process.stderr.write(`Migration failed: ${error.message}\n`);
  process.exitCode = 1;
});
