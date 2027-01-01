'use strict';

// Verifies the known Staging-only replacement invoice and reports only IDs
// needed by an old-Tenant client authorization acceptance test.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore } = adminRequire('firebase-admin/firestore');
const projectId = process.env.GCLOUD_PROJECT;
const invoiceId = 'rfstg_room_cutover_post_202703';
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST) throw new Error('Staging-only verification guard failed.');

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const db = getFirestore(app);
  const invoice = await db.doc(`Invoices/${invoiceId}`).get();
  if (!invoice.exists || invoice.get('contract_id') !== 'rfstg_contract_cutover_post') {
    throw new Error('Known Staging replacement invoice is missing or inconsistent.');
  }
  const details = await db.collection('InvoiceDetails').where('invoice_id', '==', invoiceId).get();
  if (details.empty) throw new Error('Staging invoice has no persisted detail documents.');
  const data = invoice.data();
  process.stdout.write(`${JSON.stringify({
    invoiceId,
    tenantProfileId: data.tenant_id,
    tenantUserId: data.tenant_user_id ?? null,
    detailIds: details.docs.map((doc) => doc.id),
  })}\n`);
}
main().catch((error) => { process.stderr.write(`Staging invoice fixture verification failed: ${error.message}\n`); process.exitCode = 1; });
