'use strict';

// Adds isolated Owner lifecycle fixtures only. It never changes existing docs.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore, Timestamp } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
const ownerUid = process.env.RENTFLOW_STAGING_LIFECYCLE_OWNER_UID;
if (projectId !== 'rentflow-staging-2026' ||
    process.env.FIRESTORE_EMULATOR_HOST || process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_LIFECYCLE_FIXTURES !== projectId ||
    typeof ownerUid !== 'string' || !ownerUid || ownerUid.includes('/')) {
  throw new Error('Refusing fixture creation: explicitly target Staging and pass its current Owner UID.');
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const db = getFirestore(app);
  const mapping = await db.doc(`AuthUidMappings/${ownerUid}`).get();
  const userId = mapping.get('user_document_id');
  const user = typeof userId === 'string' ? await db.doc(`Users/${userId}`).get() : null;
  if (!user?.exists || user.get('role') !== 'OWNER' || user.get('account_status') !== 'ACTIVE' ||
      user.get('firebase_uid') !== ownerUid) throw new Error('Current Staging Owner mapping could not be verified.');

  const suffix = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const ids = {
    tenant: `rf_lifecycle_tenant_${suffix}`,
    service: `rf_lifecycle_service_${suffix}`,
    notification: `rf_lifecycle_notice_${suffix}`,
    notificationTitle: `Lifecycle notice ${suffix}`,
    ownerUserId: userId,
    ownerUid,
  };
  const refs = [
    db.doc(`Tenants/${ids.tenant}`),
    db.doc(`Services/${ids.service}`),
    db.doc(`Notifications/${ids.notification}`),
  ];
  if ((await Promise.all(refs.map((ref) => ref.get()))).some((snap) => snap.exists)) {
    throw new Error('A generated lifecycle fixture ID already exists.');
  }
  const now = Timestamp.now();
  const batch = db.batch();
  batch.create(refs[0], {
    tenant_id: ids.tenant, owner_id: ownerUid, user_id: null, link_status: 'UNLINKED',
    profile_status: 'ACTIVE', full_name: `Lifecycle fixture ${suffix}`,
    phone_number: '', email: '', created_at: now, updated_at: now,
  });
  batch.create(refs[1], {
    owner_id: ownerUid, created_by: ownerUid, service_name: `Lifecycle ${suffix}`,
    pricing_type: 'FIXED', price: 123, unit: 'tháng', description: 'Isolated Staging lifecycle fixture',
    service_status: 'ACTIVE', scope_type: 'ENTIRE_SYSTEM', property_ids: [],
    billing_property_ids: [], room_ids: [], created_at: now, updated_at: now,
  });
  batch.create(refs[2], {
    notification_id: ids.notification, notification_type: 'MANAGER_ASSIGNMENT_UPDATED',
    recipient_user_id: userId, recipient_role: 'OWNER', owner_id: ownerUid,
    title: ids.notificationTitle, body: `Fixture Staging ${suffix}`,
    is_read: false, read_at: null, created_at: now,
  });
  await batch.commit();
  process.stdout.write(`${JSON.stringify(ids)}\n`);
}

main().catch((error) => {
  process.stderr.write(`Staging lifecycle fixture creation failed: ${error.message}\n`);
  process.exitCode = 1;
});
