'use strict';

// Builds an isolated Staging-only Owner contract/profile with one pending
// TenantLinkInvitation, used to validate the visible invitation cancellation.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore, FieldValue, Timestamp } = adminRequire('firebase-admin/firestore');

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
  const ownerUserId = mapping.get('user_document_id');
  const ownerUser = typeof ownerUserId === 'string' ? await db.doc(`Users/${ownerUserId}`).get() : null;
  if (!ownerUser?.exists || ownerUser.get('role') !== 'OWNER' || ownerUser.get('firebase_uid') !== owner.uid ||
      ownerUser.get('account_status') !== 'ACTIVE') throw new Error('Active Staging Owner mapping could not be verified.');

  const suffix = `${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const propertyId = `rf_lifecycle_invite_property_${suffix}`;
  const roomId = `rf_lifecycle_invite_room_${suffix}`;
  const tenantId = `rf_lifecycle_invite_tenant_${suffix}`;
  const contractId = `rf_lifecycle_invite_contract_${suffix}`;
  const invitationId = `${require('node:crypto').randomBytes(32).toString('hex')}`;
  const now = Timestamp.now();
  const start = new Date(Date.now() - 86400000);
  const end = new Date(Date.now() + 300 * 86400000);
  const batch = db.batch();
  batch.create(db.doc(`Properties/${propertyId}`), {
    owner_id: owner.uid, property_name: `Lifecycle invite ${suffix}`,
    address: 'Staging test property', property_status: 'ACTIVE',
    floor_count: 1, created_at: now,
  });
  batch.create(db.doc(`Rooms/${roomId}`), {
    property_id: propertyId, room_number: `I-${suffix.slice(-4)}`,
    room_status: 'OCCUPIED', area: 20, base_rent: 1000000, note: '',
    floor: 1, room_type: 'STANDARD', created_at: now,
  });
  batch.create(db.doc(`Tenants/${tenantId}`), {
    tenant_id: tenantId, owner_id: owner.uid, user_id: null,
    link_status: 'UNLINKED', profile_status: 'ACTIVE',
    full_name: `Unlinked Staging Tenant ${suffix}`, phone_number: '0900000001',
    email: '', created_for_contract_id: contractId,
    created_at: now, updated_at: now,
  });
  batch.create(db.doc(`Contracts/${contractId}`), {
    contract_id: contractId, owner_id: owner.uid, property_id: propertyId,
    room_id: roomId, tenant_id: tenantId, representative_tenant_id: tenantId,
    contract_status: 'ACTIVE', start_date: Timestamp.fromDate(start),
    move_in_date: Timestamp.fromDate(start), end_date: Timestamp.fromDate(end),
    move_out_date: null, monthly_rent: 1000000, deposit_amount: 1000000,
    note: 'Staging invitation cancellation fixture', created_by: owner.uid,
    signed_at: now, created_at: now, updated_at: now,
  });
  batch.create(db.doc(`ContractRoomLocks/${roomId}`), {
    owner_id: owner.uid, property_id: propertyId, room_id: roomId,
    contract_id: contractId, created_at: now, updated_at: now,
  });
  batch.create(db.doc(`TenantLinkInvitations/${invitationId}`), {
    owner_id: owner.uid, tenant_id: tenantId, status: 'PENDING',
    created_by: owner.uid, created_at: FieldValue.serverTimestamp(),
    expires_at: Timestamp.fromDate(new Date(Date.now() + 7 * 86400000)),
  });
  await batch.commit();
  process.stdout.write(`${JSON.stringify({ propertyId, roomId, tenantId, contractId, invitationId })}\n`);
}

main().catch((error) => {
  process.stderr.write(`Staging Tenant invitation fixture failed: ${error.message}\n`);
  process.exitCode = 1;
});
