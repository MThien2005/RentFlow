'use strict';

// Creates an isolated Staging property, room, active electricity rate, and a
// confirmed reading explicitly linked to that rate. Owner UI acceptance must
// retain the rate as history and end its effective interval.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore, FieldValue, Timestamp } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
const ownerUid = process.env.RENTFLOW_STAGING_LIFECYCLE_OWNER_UID;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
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

  const suffix = `${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const propertyId = `rf_lifecycle_used_rate_property_${suffix}`;
  const roomId = `rf_lifecycle_used_rate_room_${suffix}`;
  const tenantId = `rf_lifecycle_used_rate_tenant_${suffix}`;
  const contractId = `rf_lifecycle_used_rate_contract_${suffix}`;
  const rateId = `rf_lifecycle_used_rate_${suffix}`;
  const readingId = `rf_lifecycle_used_rate_reading_${suffix}`;
  const now = Timestamp.now();
  const batch = db.batch();
  batch.create(db.doc(`Properties/${propertyId}`), {
    owner_id: ownerUid, property_name: `Lifecycle used rate ${suffix}`,
    address: 'Staging utility history fixture', property_status: 'ACTIVE',
    floor_count: 1, created_at: now,
  });
  batch.create(db.doc(`Rooms/${roomId}`), {
    property_id: propertyId, room_number: `UR-${suffix.slice(-4)}`,
    room_status: 'OCCUPIED', area: 20, base_rent: 1000000, note: '',
    floor: 1, room_type: 'STANDARD', electricity_billing_mode: 'BY_KWH',
    water_billing_mode: 'BY_M3', created_at: now,
  });
  batch.create(db.doc(`UtilityRates/${rateId}`), {
    owner_id: ownerUid, property_id: propertyId, utility_type: 'ELECTRICITY',
    unit: 'kWh', unit_price: 3800, effective_from: now, effective_to: null,
    created_by: ownerUid, created_at: now, updated_at: now,
  });
  batch.create(db.doc(`Tenants/${tenantId}`), {
    tenant_id: tenantId, owner_id: ownerUid, user_id: null,
    link_status: 'UNLINKED', profile_status: 'ACTIVE',
    full_name: `Used Rate Staging Tenant ${suffix}`, phone_number: '0900000003',
    email: '', created_for_contract_id: contractId,
    created_at: now, updated_at: now,
  });
  batch.create(db.doc(`Contracts/${contractId}`), {
    contract_id: contractId, owner_id: ownerUid, property_id: propertyId,
    room_id: roomId, tenant_id: tenantId, representative_tenant_id: tenantId,
    contract_status: 'ACTIVE', start_date: Timestamp.fromDate(new Date(Date.now() - 86400000)),
    move_in_date: Timestamp.fromDate(new Date(Date.now() - 86400000)),
    end_date: Timestamp.fromDate(new Date(Date.now() + 300 * 86400000)),
    move_out_date: null, monthly_rent: 1000000, deposit_amount: 1000000,
    note: 'Staging used utility rate archive fixture', created_by: ownerUid,
    signed_at: now, created_at: now, updated_at: now,
  });
  batch.create(db.doc(`ContractRoomLocks/${roomId}`), {
    owner_id: ownerUid, property_id: propertyId, room_id: roomId,
    contract_id: contractId, created_at: now, updated_at: FieldValue.serverTimestamp(),
  });
  batch.create(db.doc(`Properties/${propertyId}/UtilityRateLocks/ELECTRICITY`), {
    owner_id: ownerUid, property_id: propertyId, utility_type: 'ELECTRICITY',
    current_rate_id: rateId, previous_rate_id: null, updated_at: FieldValue.serverTimestamp(),
  });
  batch.create(db.doc(`UtilityReadings/${readingId}`), {
    owner_id: ownerUid, property_id: propertyId, room_id: roomId,
    utility_type: 'ELECTRICITY', unit: 'kWh', billing_period: '12/2099',
    period_month: '12', period_year: '2099', previous_reading: 10, current_reading: 11,
    previous_reading_id: null, utility_rate_id: rateId, reading_status: 'CONFIRMED',
    recorded_at: now, recorded_by: ownerUid, confirmed_at: now, confirmed_by: ownerUid,
    note: 'Isolated Staging used-rate archive acceptance fixture',
  });
  batch.create(db.doc(`UtilityReadingLocks/${roomId}_ELECTRICITY`), {
    owner_id: ownerUid, property_id: propertyId, room_id: roomId,
    utility_type: 'ELECTRICITY', current_reading_id: readingId,
    previous_reading_id: null, updated_at: FieldValue.serverTimestamp(),
  });
  await batch.commit();
  process.stdout.write(`${JSON.stringify({ propertyId, roomId, tenantId, contractId, rateId, readingId })}\n`);
}

main().catch((error) => {
  process.stderr.write(`Staging used utility rate fixture failed: ${error.message}\n`);
  process.exitCode = 1;
});
