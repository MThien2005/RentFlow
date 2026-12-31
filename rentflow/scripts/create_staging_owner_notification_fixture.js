'use strict';

// Creates one isolated Owner notice for the Staging notification UI test.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore, FieldValue } = adminRequire('firebase-admin/firestore');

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
  const profile = typeof userId === 'string' ? await db.doc(`Users/${userId}`).get() : null;
  if (!profile?.exists || profile.get('role') !== 'OWNER' ||
      profile.get('account_status') !== 'ACTIVE' || profile.get('firebase_uid') !== owner.uid) {
    throw new Error('Active Staging Owner mapping could not be verified.');
  }
  const suffix = `${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const id = `rf_notification_owner_${suffix}`;
  await db.doc(`Notifications/${id}`).create({
    notification_id: id,
    notification_type: 'MANAGER_ASSIGNMENT_UPDATED',
    recipient_user_id: userId,
    recipient_role: 'OWNER',
    owner_id: owner.uid,
    title: `Staging Owner notice ${suffix}`,
    body: 'Fixture riêng cho nghiệm thu thông báo.',
    is_read: false,
    read_at: null,
    created_at: FieldValue.serverTimestamp(),
  });
  process.stdout.write(`${JSON.stringify({ notificationId: id, notificationTitle: `Staging Owner notice ${suffix}` })}\n`);
}

main().catch((error) => {
  process.stderr.write(`Staging Owner notification fixture failed: ${error.message}\n`);
  process.exitCode = 1;
});
