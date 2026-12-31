'use strict';

// Repairs only the synthetic three-contract invoice fixture on Firebase
// Staging. It keeps each Tenant profile bound to exactly one contract, which
// is required for the bills-only Manager read Rules. Production and Emulator
// targets are rejected.
const { createRequire } = require('node:module');
const fs = require('node:fs/promises');
const path = require('node:path');
const crypto = require('node:crypto');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_FIXTURE_REPAIR !== projectId) {
  throw new Error('Refusing: explicitly target Firebase Staging only.');
}

const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
const db = getFirestore(app);
const ownerId = 'YNNawrPtISdXrtgzPdlSe6Qebs23';
const linkedTenantUserDocumentId = 'rfstg_tenant_user_01';
const fixtures = [
  { contractId: 'rfstg_contract_no_invoice', profileId: 'rfstg_tenant_profile_01', keepLinked: true },
  { contractId: 'rfstg_contract_paid', profileId: 'rfstg_tenant_profile_paid_manager', invoiceId: 'rfstg_invoice_paid' },
  { contractId: 'rfstg_contract_unpaid', profileId: 'rfstg_tenant_profile_unpaid_manager', invoiceId: 'rfstg_invoice_unpaid' },
];

async function main() {
  const linkedUser = await db.doc(`Users/${linkedTenantUserDocumentId}`).get();
  if (!linkedUser.exists || linkedUser.data().role !== 'TENANT' ||
      linkedUser.data().account_status !== 'ACTIVE') {
    throw new Error('Synthetic linked Tenant Auth profile is not active.');
  }
  const linkedMapping = await db.doc(`AuthUidMappings/${linkedUser.data().firebase_uid}`).get();
  if (!linkedMapping.exists || linkedMapping.data().user_document_id !== linkedTenantUserDocumentId ||
      linkedMapping.data().user_id !== linkedUser.data().user_id) {
    throw new Error('Synthetic Tenant Auth UID mapping is inconsistent.');
  }
  const backup = { projectId, capturedAt: new Date().toISOString(), documents: {} };
  for (const fixture of fixtures) {
    const contractRef = db.doc(`Contracts/${fixture.contractId}`);
    const contract = await contractRef.get();
    if (!contract.exists || contract.data().owner_id !== ownerId ||
        contract.data().property_id !== 'rfstg_property_01') {
      throw new Error(`Unexpected synthetic contract: ${fixture.contractId}`);
    }
    const previousProfileId = contract.data().tenant_id;
    const previousProfile = await db.doc(`Tenants/${previousProfileId}`).get();
    backup.documents[contractRef.path] = contract.data();
    if (previousProfile.exists) backup.documents[previousProfile.ref.path] = previousProfile.data();
    const invoices = await db.collection('Invoices').where('contract_id', '==', fixture.contractId).get();
    for (const invoice of invoices.docs) {
      if (invoice.data().owner_id !== ownerId) throw new Error(`Unexpected invoice owner: ${invoice.id}`);
      backup.documents[invoice.ref.path] = invoice.data();
      const details = await db.collection('InvoiceDetails').where('invoice_id', '==', invoice.id).get();
      for (const detail of details.docs) backup.documents[detail.ref.path] = detail.data();
      const payments = await db.collection('PaymentTransactions').where('invoice_id', '==', invoice.id).get();
      for (const payment of payments.docs) backup.documents[payment.ref.path] = payment.data();
    }
  }
  const backupPath = `/tmp/rentflow-staging-manager-invoice-fixture-backup-${Date.now()}.json`;
  const backupBytes = Buffer.from(JSON.stringify(backup, null, 2));
  await fs.writeFile(backupPath, backupBytes, { mode: 0o600 });
  const backupSha256 = crypto.createHash('sha256').update(backupBytes).digest('hex');

  const batch = db.batch();
  for (const fixture of fixtures) {
    const contractRef = db.doc(`Contracts/${fixture.contractId}`);
    const contractSnap = await contractRef.get();
    const oldProfileId = contractSnap.data().tenant_id;
    const oldProfileSnap = await db.doc(`Tenants/${oldProfileId}`).get();
    const oldProfile = oldProfileSnap.data() || {};
    const profileRef = db.doc(`Tenants/${fixture.profileId}`);
    const existingProfile = await profileRef.get();
    const profileContractId = existingProfile.exists
      ? existingProfile.data().created_for_contract_id
      : null;
    if (typeof profileContractId === 'string' && profileContractId !== fixture.contractId) {
      throw new Error(`Target Tenant profile is already bound elsewhere: ${fixture.profileId}`);
    }
    const profile = fixture.keepLinked
      ? { ...oldProfile, tenant_id: fixture.profileId, created_for_contract_id: fixture.contractId }
      : {
          tenant_id: fixture.profileId,
          owner_id: ownerId,
          user_id: linkedTenantUserDocumentId,
          link_status: 'LINKED',
          full_name: `Staging invoice fixture ${fixture.contractId}`,
          email: oldProfile.email || '',
          phone_number: '',
          created_for_contract_id: fixture.contractId,
        };
    batch.set(profileRef, profile, { merge: true });
    batch.update(contractRef, { tenant_id: fixture.profileId, representative_tenant_id: fixture.profileId });
    const invoices = await db.collection('Invoices').where('contract_id', '==', fixture.contractId).get();
    for (const invoice of invoices.docs) {
      batch.update(invoice.ref, { tenant_id: fixture.profileId, tenant_user_id: profile.user_id ?? null });
      const details = await db.collection('InvoiceDetails').where('invoice_id', '==', invoice.id).get();
      for (const detail of details.docs) batch.update(detail.ref, { tenant_id: fixture.profileId, tenant_user_id: profile.user_id ?? null });
      const payments = await db.collection('PaymentTransactions').where('invoice_id', '==', invoice.id).get();
      for (const payment of payments.docs) batch.update(payment.ref, { tenant_id: fixture.profileId });
    }
  }
  await batch.commit();
  process.stdout.write(`Staging fixture profiles normalized: ${fixtures.length}; backup=${backupPath}; sha256=${backupSha256}\n`);
}

main().catch((error) => {
  process.stderr.write(`Staging fixture repair failed: ${error.message}\n`);
  process.exitCode = 1;
});
