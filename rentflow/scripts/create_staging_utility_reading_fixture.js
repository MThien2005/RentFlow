'use strict';

// Creates one isolated, unreferenced Staging reading and matching meter lock.
// Only an Owner-owned room with no existing readings or meter locks is used.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore, FieldValue } = adminRequire('firebase-admin/firestore');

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

  const properties = await db.collection('Properties').where('owner_id', '==', ownerUid).get();
  let selected = null;
  for (const property of properties.docs) {
    const rooms = await db.collection('Rooms').where('property_id', '==', property.id).get();
    for (const room of rooms.docs) {
      if (room.get('archived_at') != null || room.get('room_status') !== 'AVAILABLE') continue;
      const [readings, electricityLock, waterLock] = await Promise.all([
        db.collection('UtilityReadings').where('room_id', '==', room.id).get(),
        db.doc(`UtilityReadingLocks/${room.id}_ELECTRICITY`).get(),
        db.doc(`UtilityReadingLocks/${room.id}_WATER`).get(),
      ]);
      if (readings.empty && !electricityLock.exists && !waterLock.exists) {
        selected = { propertyId: property.id, roomId: room.id };
        break;
      }
    }
    if (selected) break;
  }
  if (!selected) throw new Error('No unused, unreferenced Staging room is available.');

  const readingId = `rf_lifecycle_reading_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const readingRef = db.collection('UtilityReadings').doc(readingId);
  const lockRef = db.collection('UtilityReadingLocks').doc(`${selected.roomId}_ELECTRICITY`);
  const [readingCheck, lockCheck] = await Promise.all([readingRef.get(), lockRef.get()]);
  if (readingCheck.exists || lockCheck.exists) throw new Error('Fixture ID or meter lock collision.');
  const now = FieldValue.serverTimestamp();
  const batch = db.batch();
  batch.create(readingRef, {
    owner_id: ownerUid, property_id: selected.propertyId, room_id: selected.roomId,
    utility_type: 'ELECTRICITY', unit: 'kWh', billing_period: '12/2099',
    period_month: '12', period_year: '2099', previous_reading: 10, current_reading: 11,
    previous_reading_id: null, reading_status: 'CONFIRMED', recorded_at: now,
    recorded_by: ownerUid, confirmed_at: now, confirmed_by: ownerUid,
    note: 'Isolated Staging lifecycle acceptance fixture',
  });
  batch.create(lockRef, {
    owner_id: ownerUid, property_id: selected.propertyId, room_id: selected.roomId,
    utility_type: 'ELECTRICITY', current_reading_id: readingId, previous_reading_id: null,
    updated_at: now,
  });
  await batch.commit();
  process.stdout.write(`${JSON.stringify({ ...selected, readingId })}\n`);
}

main().catch((error) => {
  process.stderr.write(`Staging utility fixture creation failed: ${error.message}\n`);
  process.exitCode = 1;
});
