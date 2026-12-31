'use strict';

// Normalize only the explicitly identified synthetic Staging migration
// fixture. It preserves the invoice amount, state, payment and every document.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore, FieldValue } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
const fixtures = [
  { invoiceId: 'rfstg_room_cutover_pre_202612', detailIds: ['rfstg_room_cutover_pre_202612_0'] },
  { invoiceId: 'rfstg_invoice_paid', detailIds: ['rfstg_invoice_paid_0'] },
];
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_CUTOVER_FIXTURE !== projectId) {
  throw new Error('Refusing to normalize outside the named Staging fixture.');
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const db = getFirestore(app);
  const normalized = [];
  for (const fixture of fixtures) {
    const invoiceRef = db.doc(`Invoices/${fixture.invoiceId}`);
    const invoice = await invoiceRef.get();
    const details = await Promise.all(fixture.detailIds.map((id) => db.doc(`InvoiceDetails/${id}`).get()));
    if (!invoice.exists || details.some((detail) => !detail.exists || detail.get('invoice_id') !== fixture.invoiceId) ||
        invoice.get('invoice_status') !== 'PAID' || invoice.get('owner_id') !== 'YNNawrPtISdXrtgzPdlSe6Qebs23') {
      throw new Error('Named synthetic invoice/detail fixture does not match expected identity.');
    }
    await invoiceRef.update({ detail_ids: fixture.detailIds, detail_count: fixture.detailIds.length,
      updated_at: FieldValue.serverTimestamp() });
    const verified = await invoiceRef.get();
    if (verified.get('detail_ids')?.length !== fixture.detailIds.length ||
        verified.get('total_amount') !== invoice.get('total_amount') || verified.get('invoice_status') !== 'PAID') {
      throw new Error('Fixture normalization did not preserve invoice business state.');
    }
    normalized.push({ invoiceId: fixture.invoiceId, detailCount: fixture.detailIds.length });
  }
  process.stdout.write(JSON.stringify({ projectId, fixtureOnly: true, normalized,
    amountPreserved: true, statusPreserved: true }) + '\n');
  await app.delete();
}

main().catch((error) => {
  process.stderr.write(`Staging fixture normalization failed: ${error.code || 'error'}\n`);
  process.exitCode = 1;
});
