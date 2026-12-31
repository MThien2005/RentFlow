'use strict';

// Repairs only the fixture created by create_staging_payos_10k_fixture.js.
// Never use this script against Production or any other room.
const { createRequire } = require('node:module');
const path = require('node:path');
const adminRequire = createRequire(path.resolve('backend/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore } = adminRequire('firebase-admin/firestore');

const projectId = 'rentflow-staging-2026';
const roomId = 'rfstg_payos01_53959cc743';
const propertyId = 'rfstg_test_payos_53959cc743';
const contractId = 'rfstg_payos_contract_53959cc743';
if (process.env.RENTFLOW_ENV !== 'staging' || process.env.FIREBASE_PROJECT_ID !== projectId ||
    process.env.GCLOUD_PROJECT !== projectId || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  throw new Error('Refusing fixture repair: explicit Firebase Staging target is required.');
}

const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
if (app.options.projectId !== projectId) throw new Error('Admin SDK project mismatch.');
const db = getFirestore(app);

async function main() {
  const roomRef = db.doc(`Rooms/${roomId}`);
  const [room, property, contract, invoice] = await Promise.all([
    roomRef.get(),
    db.doc(`Properties/${propertyId}`).get(),
    db.doc(`Contracts/${contractId}`).get(),
    db.doc(`Invoices/${roomId}_202612_${contractId}`).get(),
  ]);
  if (!room.exists || !property.exists || !contract.exists || !invoice.exists ||
      room.get('property_id') !== propertyId || property.get('property_name') !== 'TEST PAYOS' ||
      contract.get('room_id') !== roomId || contract.get('property_id') !== propertyId ||
      invoice.get('room_id') !== roomId || invoice.get('contract_id') !== contractId ||
      room.get('note') !== undefined) {
    throw new Error('The exact demo fixture no longer matches the expected repair scope.');
  }
  await roomRef.update({ note: '' });
  const repaired = await roomRef.get();
  if (repaired.get('note') !== '') throw new Error('Fixture repair could not be verified.');
  process.stdout.write(JSON.stringify({ projectId, roomId, repairedField: 'note', verified: true }) + '\n');
}

main().catch((error) => {
  process.stderr.write(JSON.stringify({ fixtureRepair: false, code: error.code || error.name || 'REPAIR_FAILED' }) + '\n');
  process.exitCode = 1;
});
