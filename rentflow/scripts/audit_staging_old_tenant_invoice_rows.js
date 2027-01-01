'use strict';

// Read-only, field-limited audit for the synthetic old-Tenant Staging account.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST) throw new Error('Staging-only guard failed.');

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  const user = await auth.getUserByEmail('tenant.rfstg@rentflow.invalid');
  const mapping = await db.doc(`AuthUidMappings/${user.uid}`).get();
  const userDocumentId = mapping.get('user_document_id');
  const profiles = await db.collection('Tenants').where('user_id', '==', userDocumentId)
    .where('link_status', '==', 'LINKED').get();
  const rows = [];
  for (const profile of profiles.docs) {
    const invoices = await db.collection('Invoices').where('tenant_id', '==', profile.id)
      .where('owner_id', '==', profile.get('owner_id')).get();
    const invoiceRows = [];
    for (const invoice of invoices.docs) {
      const details = await db.collection('InvoiceDetails').where('invoice_id', '==', invoice.id).get();
      invoiceRows.push({ id: invoice.id,
        status: invoice.get('invoice_status'), tenantUserLinked: invoice.get('tenant_user_id') === userDocumentId,
        tenantUserNull: invoice.get('tenant_user_id') == null,
        detailIds: invoice.get('detail_ids') ?? null, detailCount: invoice.get('detail_count') ?? null,
        actualDetailIds: details.docs.map((detail) => detail.id) });
    }
    rows.push({ profileId: profile.id, ownerId: profile.get('owner_id'), invoiceCount: invoices.size,
      invoices: invoiceRows });
  }
  process.stdout.write(JSON.stringify({ projectId, profileCount: profiles.size, rows }) + '\n');
  await app.delete();
}
main().catch((error) => {
  process.stderr.write(`Staging invoice audit failed: ${error.code || 'error'}\n`);
  process.exitCode = 1;
});
