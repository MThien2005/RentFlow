'use strict';

// Creates one isolated pending repair request for a linked Staging Tenant with
// a current active contract. No existing business document is updated.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore, FieldValue } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
const email = process.env.RENTFLOW_STAGING_MAINTENANCE_EMAIL;
if (projectId !== 'rentflow-staging-2026' ||
    process.env.FIRESTORE_EMULATOR_HOST || process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_LIFECYCLE_FIXTURES !== projectId ||
    !['tenant.rfstg@rentflow.invalid', 'tenant.replacement.rfstg@rentflow.invalid'].includes(email)) {
  throw new Error('Refusing fixture creation: select an explicitly allowed Staging Tenant.');
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  const account = await auth.getUserByEmail(email);
  const mapping = await db.doc(`AuthUidMappings/${account.uid}`).get();
  const userId = mapping.get('user_document_id');
  const user = typeof userId === 'string' ? await db.doc(`Users/${userId}`).get() : null;
  if (!user?.exists || user.get('role') !== 'TENANT' || user.get('account_status') !== 'ACTIVE' ||
      user.get('firebase_uid') !== account.uid) throw new Error('Active Tenant mapping could not be verified.');
  const profiles = await db.collection('Tenants').where('user_id', '==', userId)
    .where('link_status', '==', 'LINKED').get();
  let selected = null;
  for (const profile of profiles.docs) {
    const contracts = await db.collection('Contracts').where('tenant_id', '==', profile.id)
      .where('contract_status', '==', 'ACTIVE').get();
    for (const contract of contracts.docs) {
      const property = await db.doc(`Properties/${contract.get('property_id')}`).get();
      const room = await db.doc(`Rooms/${contract.get('room_id')}`).get();
      if (property.exists && room.exists && property.get('owner_id') === profile.get('owner_id') &&
          room.get('property_id') === property.id && contract.get('owner_id') === property.get('owner_id')) {
        selected = { tenantId: profile.id, ownerId: property.get('owner_id'), propertyId: property.id,
          roomId: room.id, roomCode: room.get('room_number') || room.get('room_code') || room.id };
        break;
      }
    }
    if (selected) break;
  }
  if (!selected) throw new Error('No linked Staging Tenant profile with an active, consistent contract.');

  const requestId = `rf_lifecycle_cancel_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const requestRef = db.collection('MaintenanceRequests').doc(requestId);
  if ((await requestRef.get()).exists) throw new Error('Fixture request ID collision.');
  await requestRef.create({
    request_id: requestId, tenant_id: selected.tenantId, owner_id: selected.ownerId,
    property_id: selected.propertyId, room_id: selected.roomId, room_code: selected.roomCode,
    issue_type: 'other', title: 'Lifecycle Staging cancellation fixture',
    description: 'Synthetic pending request for Staging AppRouter acceptance.',
    image_urls: [], request_status: 'PENDING', created_at: FieldValue.serverTimestamp(),
  });
  process.stdout.write(`${JSON.stringify({ requestId, tenantId: selected.tenantId, propertyId: selected.propertyId, roomId: selected.roomId })}\n`);
}

main().catch((error) => {
  process.stderr.write(`Staging maintenance fixture creation failed: ${error.message}\n`);
  process.exitCode = 1;
});
