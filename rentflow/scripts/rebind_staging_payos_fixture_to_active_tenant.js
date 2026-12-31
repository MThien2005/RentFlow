'use strict';

// Repairs only the synthetic fixture created by create_staging_payos_10k_fixture.js.
const { createRequire } = require('node:module');
const path = require('node:path');
const adminRequire = createRequire(path.resolve('backend/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore, FieldValue } = adminRequire('firebase-admin/firestore');

const projectId = 'rentflow-staging-2026';
const contractId = 'rfstg_payos_contract_53959cc743';
const invoiceId = 'rfstg_payos01_53959cc743_202612_rfstg_payos_contract_53959cc743';
const oldTenantProfileId = 'rfstg_tenant_cutover_pre';
const newTenantProfileId = 'rfstg_tenant_cutover_post';
if (process.env.RENTFLOW_ENV !== 'staging' || process.env.FIREBASE_PROJECT_ID !== projectId ||
    process.env.GCLOUD_PROJECT !== projectId || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  throw new Error('Refusing fixture repair: explicit Firebase Staging target is required.');
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin SDK project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  const [owner, tenant] = await Promise.all([
    auth.getUserByEmail('owner.rfstg@rentflow.invalid'),
    auth.getUserByEmail('tenant.replacement.rfstg@rentflow.invalid'),
  ]);
  const [ownerMapping, tenantMapping] = await Promise.all([
    db.doc(`AuthUidMappings/${owner.uid}`).get(),
    db.doc(`AuthUidMappings/${tenant.uid}`).get(),
  ]);
  if (!ownerMapping.exists || !tenantMapping.exists) throw new Error('Required account mapping missing.');
  const ownerUser = await db.doc(`Users/${ownerMapping.get('user_document_id')}`).get();
  const newProfile = await db.doc(`Tenants/${newTenantProfileId}`).get();
  const oldProfile = await db.doc(`Tenants/${oldTenantProfileId}`).get();
  const targetUserId = tenantMapping.get('user_document_id');
  const targetUser = await db.doc(`Users/${targetUserId}`).get();
  if (!ownerUser.exists || ownerUser.get('role') !== 'OWNER' || ownerUser.get('firebase_uid') !== owner.uid ||
      !targetUser.exists || targetUser.get('role') !== 'TENANT' || targetUser.get('account_status') !== 'ACTIVE' ||
      targetUser.get('firebase_uid') !== tenant.uid || !newProfile.exists ||
      newProfile.get('owner_id') !== owner.uid || newProfile.get('user_id') !== targetUserId ||
      newProfile.get('link_status') !== 'LINKED' || !oldProfile.exists || oldProfile.get('owner_id') !== owner.uid) {
    throw new Error('Replacement Tenant profile is not a verified linked profile for this Owner.');
  }
  const [invoice, auditPointer, summary, payments, orders] = await Promise.all([
    db.doc(`Invoices/${invoiceId}`).get(),
    db.doc(`InvoiceDeletionAuditPointers/${invoiceId}`).get(),
    db.doc(`ContractBillingSummaries/${contractId}`).get(),
    db.collection('PaymentTransactions').where('invoice_id', '==', invoiceId).get(),
    db.collection('PayOSPaymentOrders').where('invoice_id', '==', invoiceId).get(),
  ]);
  if (invoice.exists || !auditPointer.exists || payments.size !== 0 || orders.size !== 0 ||
      !summary.exists || summary.get('unpaid_invoice_count') !== 0) {
    throw new Error('Fixture is not safely clear for Tenant reassignment; no write performed.');
  }
  const contractRef = db.doc(`Contracts/${contractId}`);
  await db.runTransaction(async (tx) => {
    const current = await tx.get(contractRef);
    if (!current.exists || current.get('owner_id') !== owner.uid ||
        current.get('room_id') !== 'rfstg_payos01_53959cc743' ||
        current.get('tenant_id') !== oldTenantProfileId ||
        current.get('representative_tenant_id') !== oldTenantProfileId ||
        current.get('contract_status') !== 'ACTIVE') {
      throw new Error('Synthetic contract changed unexpectedly; no write performed.');
    }
    tx.update(contractRef, { tenant_id: newTenantProfileId,
      representative_tenant_id: newTenantProfileId,
      updated_at: FieldValue.serverTimestamp() });
  });
  console.log(JSON.stringify({ projectId, contractId, tenantProfileId: newTenantProfileId,
    accountRoleVerified: 'TENANT', invoiceAbsent: true, paymentRows: 0,
    paymentOrders: 0, summaryUnpaidCount: 0, changedOnlySyntheticContract: true }));
}

main().catch((error) => {
  console.error(JSON.stringify({ fixtureRebind: false, code: error.code || error.name || 'REPAIR_FAILED' }));
  process.exitCode = 1;
});
