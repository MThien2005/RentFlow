'use strict';

// Creates an isolated Staging property, room, and ended contract so Owner UI
// can prove history is archived rather than cascaded away.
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
  if (!user?.exists || user.get('role') !== 'OWNER' || user.get('firebase_uid') !== owner.uid ||
      user.get('account_status') !== 'ACTIVE') throw new Error('Active Staging Owner mapping could not be verified.');
  const suffix = `${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const propertyId = `rf_lifecycle_history_property_${suffix}`;
  const roomId = `rf_lifecycle_history_room_${suffix}`;
  const tenantId = `rf_lifecycle_history_tenant_${suffix}`;
  const contractId = `rf_lifecycle_history_contract_${suffix}`;
  const now = Timestamp.now();
  const start = Timestamp.fromDate(new Date(Date.now() - 400 * 86400000));
  const end = Timestamp.fromDate(new Date(Date.now() - 10 * 86400000));
  const batch = db.batch();
  batch.create(db.doc(`Properties/${propertyId}`), {
    owner_id: owner.uid, property_name: `Lifecycle history ${suffix}`,
    address: 'Staging history test property', property_status: 'ACTIVE',
    floor_count: 1, created_at: now,
  });
  batch.create(db.doc(`Rooms/${roomId}`), {
    property_id: propertyId, room_number: `H-${suffix.slice(-4)}`,
    room_status: 'AVAILABLE', area: 20, base_rent: 1000000, note: '',
    floor: 1, room_type: 'STANDARD', created_at: now,
  });
  batch.create(db.doc(`Tenants/${tenantId}`), {
    tenant_id: tenantId, owner_id: owner.uid, user_id: null,
    link_status: 'UNLINKED', profile_status: 'ACTIVE',
    full_name: `Archived Staging Tenant ${suffix}`, phone_number: '0900000002',
    email: '', created_for_contract_id: contractId, created_at: now, updated_at: now,
  });
  batch.create(db.doc(`Contracts/${contractId}`), {
    contract_id: contractId, owner_id: owner.uid, property_id: propertyId,
    room_id: roomId, tenant_id: tenantId, representative_tenant_id: tenantId,
    contract_status: 'ENDED', start_date: start, move_in_date: start, end_date: end,
    move_out_date: end, monthly_rent: 1000000, deposit_amount: 1000000,
    note: 'Staging historical retention fixture', created_by: owner.uid,
    signed_at: start, created_at: start, updated_at: end,
  });
  batch.create(db.doc(`ContractRoomLocks/${roomId}`), {
    owner_id: owner.uid, property_id: propertyId, room_id: roomId,
    contract_id: null, created_at: now, updated_at: now,
  });
  await batch.commit();
  process.stdout.write(`${JSON.stringify({ propertyId, propertyName: `Lifecycle history ${suffix}`, roomId, tenantId, contractId })}\n`);
}
main().catch((error) => { process.stderr.write(`Staging history fixture failed: ${error.message}\n`); process.exitCode = 1; });
