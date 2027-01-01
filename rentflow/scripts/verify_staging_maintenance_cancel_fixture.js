'use strict';

const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore } = adminRequire('firebase-admin/firestore');
const projectId = process.env.GCLOUD_PROJECT;
const requestId = process.env.RENTFLOW_STAGING_MAINTENANCE_REQUEST_ID;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST || typeof requestId !== 'string' ||
    !requestId.startsWith('rf_lifecycle_cancel_')) throw new Error('Verification is restricted to a lifecycle Staging fixture.');
async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const db = getFirestore(app);
  const request = await db.doc(`MaintenanceRequests/${requestId}`).get();
  const notice = await db.doc(`Notifications/${requestId}_MAINTENANCE_OWNER`).get();
  const data = request.data();
  const noticeData = notice.data();
  if (!request.exists || data?.request_status !== 'CANCELLED' ||
      data.cancelled_by == null || !notice.exists ||
      noticeData?.maintenance_request_id !== requestId ||
      noticeData.owner_id !== data.owner_id || noticeData.recipient_user_id !== data.owner_id) {
    throw new Error('Cancellation or Owner notification did not persist consistently.');
  }
  process.stdout.write('{"cancelled":true,"ownerNotification":true,"consistentOwner":true}\n');
}
main().catch((error) => { process.stderr.write(`Staging cancellation verification failed: ${error.message}\n`); process.exitCode = 1; });
