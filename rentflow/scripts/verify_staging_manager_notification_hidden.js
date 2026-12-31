'use strict';

// Admin verification for a Manager notification hidden through the actual UI.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore } = adminRequire('firebase-admin/firestore');
const projectId = process.env.GCLOUD_PROJECT;
const requestId = process.env.RENTFLOW_STAGING_MANAGER_NOTICE_REQUEST_ID;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST || !requestId ||
    !requestId.startsWith('rf_lifecycle_manager_notice_')) {
  throw new Error('Staging verification scope is required.');
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  const manager = await auth.getUserByEmail('manager.acceptance.rfstg@rentflow.invalid');
  const request = await db.doc(`MaintenanceRequests/${requestId}`).get();
  const marker = await db.doc(`ManagerNotificationReads/${manager.uid}/items/${requestId}_MANAGER_MAINTENANCE_REQUEST_CREATED`).get();
  const valid = request.exists && request.get('request_status') === 'PENDING' && marker.exists &&
    marker.get('is_read') === true && marker.get('source_status') === 'HIDDEN:REQUEST_CREATED' &&
    marker.get('source_id') === requestId && marker.get('manager_id') === manager.uid;
  if (!valid) throw new Error('Hidden marker or original request is inconsistent.');
  process.stdout.write(`${JSON.stringify({ hidden: true, requestRetained: true, markerConsistent: true })}\n`);
}
main().catch((error) => { process.stderr.write(`Staging Manager notice verification failed: ${error.message}\n`); process.exitCode = 1; });
