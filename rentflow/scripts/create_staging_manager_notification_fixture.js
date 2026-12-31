'use strict';

// Creates one pending maintenance request visible to the active Staging
// Manager. The request is isolated and can be cancelled after acceptance.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore, FieldValue } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
const managerEmail = process.env.RENTFLOW_STAGING_MANAGER_NOTIFICATION_EMAIL ||
  'manager.acceptance.rfstg@rentflow.invalid';
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_LIFECYCLE_FIXTURES !== projectId ||
    !['manager.acceptance.rfstg@rentflow.invalid', 'manager.notification.rfstg@rentflow.invalid'].includes(managerEmail)) {
  throw new Error('Refusing fixture creation outside explicitly selected Staging.');
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  const manager = await auth.getUserByEmail(managerEmail);
  const mapping = await db.doc(`AuthUidMappings/${manager.uid}`).get();
  const managerUserId = mapping.get('user_document_id');
  const managerUser = typeof managerUserId === 'string'
    ? await db.doc(`Users/${managerUserId}`).get() : null;
  const assignmentRef = db.doc(`ManagerAssignments/${manager.uid}`);
  const assignment = await assignmentRef.get();
  const assignmentData = assignment.data();
  if (!managerUser?.exists || managerUser.get('role') !== 'MANAGER' ||
      managerUser.get('account_status') !== 'ACTIVE' || managerUser.get('firebase_uid') !== manager.uid ||
      assignmentData?.status !== 'ACTIVE' || assignmentData?.account_status !== 'ACTIVE' ||
      assignmentData?.firebase_uid !== manager.uid || !assignmentData.permissions?.includes('maintenance')) {
    throw new Error(`Active Manager profile and maintenance assignment could not be verified (${JSON.stringify({
      profileExists: managerUser?.exists === true,
      role: managerUser?.get('role') ?? null,
      accountStatus: managerUser?.get('account_status') ?? null,
      assignmentStatus: assignmentData?.status ?? null,
      assignmentAccountStatus: assignmentData?.account_status ?? null,
      hasMaintenancePermission: Array.isArray(assignmentData?.permissions) && assignmentData.permissions.includes('maintenance'),
    })}).`);
  }
  const properties = await assignmentRef.collection('properties').get();
  const propertyIds = new Set(properties.docs.map((doc) => doc.id));
  let selected;
  const profiles = await db.collection('Tenants').where('link_status', '==', 'LINKED').get();
  for (const profile of profiles.docs) {
    const contracts = await db.collection('Contracts').where('tenant_id', '==', profile.id)
      .where('contract_status', '==', 'ACTIVE').get();
    const contract = contracts.docs.find((doc) => propertyIds.has(doc.get('property_id')) &&
      doc.get('owner_id') === assignmentData.owner_id);
    if (!contract) continue;
    const room = await db.doc(`Rooms/${contract.get('room_id')}`).get();
    if (room.exists && room.get('property_id') === contract.get('property_id')) {
      selected = { profile, contract, room };
      break;
    }
  }
  if (!selected) throw new Error('No active linked Tenant contract exists in the Manager scope.');
  const suffix = `${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const requestId = `rf_lifecycle_manager_notice_${suffix}`;
  const ref = db.doc(`MaintenanceRequests/${requestId}`);
  await ref.create({
    request_id: requestId,
    tenant_id: selected.profile.id,
    owner_id: assignmentData.owner_id,
    property_id: selected.contract.get('property_id'),
    room_id: selected.room.id,
    room_code: selected.room.get('room_number') || selected.room.get('room_code') || selected.room.id,
    issue_type: 'other',
    title: 'Lifecycle Staging manager notice fixture',
    description: 'Synthetic pending request for Manager notification acceptance.',
    image_urls: [],
    request_status: 'PENDING',
    created_at: FieldValue.serverTimestamp(),
    updated_at: FieldValue.serverTimestamp(),
  });
  process.stdout.write(`${JSON.stringify({ requestId, propertyId: selected.contract.get('property_id') })}\n`);
}

main().catch((error) => {
  process.stderr.write(`Staging Manager notification fixture failed: ${error.message}\n`);
  process.exitCode = 1;
});
