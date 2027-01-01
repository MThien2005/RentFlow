'use strict';

// Creates one active electricity rate only where this Staging Owner has no
// existing electricity rate or lock, so deleting it can safely restore empty.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getFirestore, Timestamp, FieldValue } = adminRequire('firebase-admin/firestore');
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
  const properties = await db.collection('Properties').where('owner_id', '==', ownerUid).get();
  let selected;
  for (const property of properties.docs) {
    const rooms = await db.collection('Rooms').where('property_id', '==', property.id).get();
    const [rates, lock] = await Promise.all([
      db.collection('UtilityRates').where('property_id', '==', property.id).get(),
      property.ref.collection('UtilityRateLocks').doc('ELECTRICITY').get(),
    ]);
    const room = rooms.docs.find((doc) => doc.get('room_status') === 'AVAILABLE' && doc.get('archived_at') == null);
    if (room && !rates.docs.some((doc) => doc.get('utility_type') === 'ELECTRICITY') && !lock.exists) {
      selected = { propertyId: property.id, roomId: room.id }; break;
    }
  }
  if (!selected) throw new Error('No Owner property with a room and no electricity rate/lock is available.');
  const rateId = `rf_lifecycle_rate_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const rateRef = db.collection('UtilityRates').doc(rateId);
  const lockRef = db.doc(`Properties/${selected.propertyId}/UtilityRateLocks/ELECTRICITY`);
  const [existingRate, existingLock] = await Promise.all([rateRef.get(), lockRef.get()]);
  if (existingRate.exists || existingLock.exists) throw new Error('Fixture ID or lock collision.');
  const now = Timestamp.now();
  const batch = db.batch();
  batch.create(rateRef, { property_id: selected.propertyId, owner_id: ownerUid, utility_type: 'ELECTRICITY',
    unit: 'kWh', unit_price: 3800, created_by: ownerUid, effective_from: now, effective_to: null,
    created_at: now, updated_at: now });
  batch.create(lockRef, { owner_id: ownerUid, property_id: selected.propertyId, utility_type: 'ELECTRICITY',
    current_rate_id: rateId, previous_rate_id: null, updated_at: FieldValue.serverTimestamp() });
  await batch.commit();
  process.stdout.write(`${JSON.stringify({ ...selected, rateId })}\n`);
}
main().catch((error) => { process.stderr.write(`Staging utility rate fixture failed: ${error.message}\n`); process.exitCode = 1; });
