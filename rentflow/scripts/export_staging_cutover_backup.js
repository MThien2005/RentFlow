'use strict';

// Byte-checksummed local backup for the Staging cutover rehearsal only.
const crypto = require('node:crypto');
const fs = require('node:fs/promises');
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_BACKUP !== projectId) {
  throw new Error('Refusing backup: explicitly target Firebase Staging only.');
}

function serializable(value) {
  if (value && typeof value.toDate === 'function') return value.toDate().toISOString();
  if (Array.isArray(value)) return value.map(serializable);
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([key, child]) => [key, serializable(child)]));
  }
  return value;
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const db = getFirestore(app);
  const collections = [
    'Contracts', 'Rooms', 'Tenants', 'Invoices', 'InvoiceDetails',
    'PaymentTransactions', 'ContractBillingSummaries',
    'ContractBillingMigrationLocks', 'ContractRoomLocks', 'Notifications',
  ];
  const documents = {};
  for (const collectionName of collections) {
    const snapshot = await db.collection(collectionName).get();
    documents[collectionName] = Object.fromEntries(
      snapshot.docs.map((doc) => [doc.id, serializable(doc.data())]),
    );
  }
  const payload = {
    projectId,
    createdAt: new Date().toISOString(),
    collections: Object.fromEntries(
      Object.entries(documents).map(([name, docs]) => [name, Object.keys(docs).length]),
    ),
    documents,
  };
  const bytes = Buffer.from(JSON.stringify(payload, null, 2));
  const filePath = `/tmp/rentflow-staging-cutover-backup-${Date.now()}.json`;
  await fs.writeFile(filePath, bytes, { mode: 0o600, flag: 'wx' });
  const sha256 = crypto.createHash('sha256').update(bytes).digest('hex');
  process.stdout.write(JSON.stringify({ filePath, sha256, collections: payload.collections }) + '\n');
}

main().catch((error) => {
  process.stderr.write(`Staging backup failed: ${error.message}\n`);
  process.exitCode = 1;
});
