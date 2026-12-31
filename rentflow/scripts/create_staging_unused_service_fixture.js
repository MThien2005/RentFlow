'use strict';

// Creates one paused, unreferenced service under the verified Staging Owner.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore, FieldValue } = adminRequire('firebase-admin/firestore');
const projectId = process.env.GCLOUD_PROJECT;
const ownerUid = process.env.RENTFLOW_STAGING_LIFECYCLE_OWNER_UID;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST || process.env.RENTFLOW_STAGING_LIFECYCLE_FIXTURES !== projectId ||
    typeof ownerUid !== 'string' || !ownerUid) throw new Error('Explicit Staging Owner scope is required.');

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const db = getFirestore(app);
  const mapping = await db.doc(`AuthUidMappings/${ownerUid}`).get();
  const userId = mapping.get('user_document_id');
  const user = typeof userId === 'string' ? await db.doc(`Users/${userId}`).get() : null;
  if (!user?.exists || user.get('role') !== 'OWNER' || user.get('account_status') !== 'ACTIVE' || user.get('firebase_uid') !== ownerUid) {
    throw new Error('Current Staging Owner mapping could not be verified.');
  }
  const suffix = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const id = `rf_lifecycle_unused_service_${suffix}`;
  const ref = db.collection('Services').doc(id);
  if ((await ref.get()).exists) throw new Error('Fixture collision.');
  await ref.create({ owner_id: ownerUid, created_by: ownerUid, service_name: `Unused lifecycle ${suffix}`,
    pricing_type: 'FIXED', price: 321, unit: 'tháng', description: 'Unused Staging deletion fixture',
    service_status: 'PAUSED', scope_type: 'ENTIRE_SYSTEM', property_ids: [], billing_property_ids: [],
    room_ids: [], created_at: FieldValue.serverTimestamp(), updated_at: FieldValue.serverTimestamp() });
  process.stdout.write(`${JSON.stringify({ serviceId: id })}\n`);
}
main().catch((error) => { process.stderr.write(`Staging service fixture failed: ${error.message}\n`); process.exitCode = 1; });
