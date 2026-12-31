'use strict';

// Creates a property with a synthetic non-authenticated owner only in Staging,
// so the current Owner's client read and Backend delete are both denied.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore, Timestamp } = adminRequire('firebase-admin/firestore');
const projectId = process.env.GCLOUD_PROJECT;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_LIFECYCLE_FIXTURES !== projectId) {
  throw new Error('Refusing fixture creation outside explicitly selected Staging.');
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  const owner = await auth.getUserByEmail('owner.rfstg@rentflow.invalid');
  const mapping = await db.doc(`AuthUidMappings/${owner.uid}`).get();
  const userId = mapping.get('user_document_id');
  const user = typeof userId === 'string' ? await db.doc(`Users/${userId}`).get() : null;
  if (!user?.exists || user.get('role') !== 'OWNER' || user.get('firebase_uid') !== owner.uid) {
    throw new Error('Staging Owner mapping could not be verified.');
  }
  const suffix = `${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const propertyId = `rf_lifecycle_foreign_property_${suffix}`;
  await db.doc(`Properties/${propertyId}`).create({
    owner_id: `staging-foreign-owner-${suffix}`,
    property_name: `Foreign lifecycle fixture ${suffix}`,
    address: 'Staging isolation fixture', property_status: 'ACTIVE',
    created_at: Timestamp.now(),
  });
  process.stdout.write(`${JSON.stringify({ propertyId })}\n`);
}
main().catch((error) => { process.stderr.write(`Staging cross-owner fixture failed: ${error.message}\n`); process.exitCode = 1; });
