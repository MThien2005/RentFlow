'use strict';

// Adds one isolated payOS acceptance fixture to Firebase Staging only.
// Existing Staging documents are never overwritten or deleted.
const crypto = require('node:crypto');
const { createRequire } = require('node:module');
const path = require('node:path');
const adminRequire = createRequire(path.resolve('backend/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore, FieldValue, Timestamp } = adminRequire('firebase-admin/firestore');

const projectId = 'rentflow-staging-2026';
if (process.env.RENTFLOW_ENV !== 'staging' || process.env.FIREBASE_PROJECT_ID !== projectId ||
    process.env.GCLOUD_PROJECT !== projectId || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  throw new Error('Refusing fixture creation: explicit Firebase Staging target is required.');
}

const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
if (app.options.projectId !== projectId) throw new Error('Admin SDK project mismatch.');
const auth = getAuth(app);
const db = getFirestore(app);

async function main() {
  const [owner, tenant] = await Promise.all([
    auth.getUserByEmail('owner.rfstg@rentflow.invalid'),
    auth.getUserByEmail('tenant.rfstg@rentflow.invalid'),
  ]);
  const [ownerMapping, tenantMapping] = await Promise.all([
    db.doc(`AuthUidMappings/${owner.uid}`).get(),
    db.doc(`AuthUidMappings/${tenant.uid}`).get(),
  ]);
  if (!ownerMapping.exists || !tenantMapping.exists) throw new Error('Account mapping missing.');
  const ownerUserId = ownerMapping.get('user_document_id');
  const tenantUserId = tenantMapping.get('user_document_id');
  const [ownerUser, tenantUser, channel] = await Promise.all([
    db.doc(`Users/${ownerUserId}`).get(),
    db.doc(`Users/${tenantUserId}`).get(),
    db.doc(`OwnerPayOSChannels/${owner.uid}`).get(),
  ]);
  if (!ownerUser.exists || ownerUser.get('role') !== 'OWNER' ||
      ownerUser.get('account_status') !== 'ACTIVE' || ownerUser.get('firebase_uid') !== owner.uid ||
      !tenantUser.exists || tenantUser.get('role') !== 'TENANT' ||
      tenantUser.get('account_status') !== 'ACTIVE' || tenantUser.get('firebase_uid') !== tenant.uid ||
      !channel.exists || channel.get('owner_id') !== owner.uid ||
      channel.get('connection_status') !== 'CONNECTED' || channel.get('enabled') !== true ||
      !channel.get('encrypted_credentials')) {
    throw new Error('Owner/Tenant profile or payOS channel is not eligible.');
  }

  const tenantProfiles = await db.collection('Tenants').where('owner_id', '==', owner.uid)
    .where('user_id', '==', tenantUserId).get();
  const profile = tenantProfiles.docs.find((doc) => doc.get('link_status') === 'LINKED');
  if (!profile || profile.get('tenant_id') !== profile.id) {
    throw new Error('No linked Tenant profile for the active Staging accounts.');
  }
  const nameCollision = await db.collection('Properties')
    .where('owner_id', '==', owner.uid).where('property_name', '==', 'TEST PAYOS').limit(1).get();
  if (!nameCollision.empty) throw new Error('TEST PAYOS already exists; refusing to overwrite any data.');

  const suffix = crypto.randomBytes(5).toString('hex');
  const propertyId = `rfstg_test_payos_${suffix}`;
  const roomId = `rfstg_payos01_${suffix}`;
  const contractId = `rfstg_payos_contract_${suffix}`;
  const now = new Date();
  const start = new Date('2026-12-01T00:00:00.000Z');
  const end = new Date('2027-12-31T00:00:00.000Z');
  const propertyRef = db.doc(`Properties/${propertyId}`);
  const roomRef = db.doc(`Rooms/${roomId}`);
  const contractRef = db.doc(`Contracts/${contractId}`);
  const lockRef = db.doc(`ContractRoomLocks/${roomId}`);
  const summaryRef = db.doc(`ContractBillingSummaries/${contractId}`);
  await db.runTransaction(async (tx) => {
    const [p, r, c, l, s] = await Promise.all([
      tx.get(propertyRef), tx.get(roomRef), tx.get(contractRef), tx.get(lockRef), tx.get(summaryRef),
    ]);
    if ([p, r, c, l, s].some((doc) => doc.exists)) throw new Error('Generated fixture ID collision; refusing overwrite.');
    tx.create(propertyRef, {
      owner_id: owner.uid, property_name: 'TEST PAYOS',
      address: 'Staging acceptance fixture', property_status: 'ACTIVE',
      created_at: Timestamp.fromDate(now), updated_at: Timestamp.fromDate(now),
    });
    tx.create(roomRef, {
      owner_id: owner.uid, property_id: propertyId, room_number: 'PAYOS-01',
      room_status: 'OCCUPIED', base_rent: 10_000, area: 20,
      note: '',
      created_at: Timestamp.fromDate(now), updated_at: Timestamp.fromDate(now),
    });
    tx.create(contractRef, {
      contract_id: contractId, owner_id: owner.uid, property_id: propertyId,
      room_id: roomId, tenant_id: profile.id, representative_tenant_id: profile.id,
      contract_status: 'ACTIVE', start_date: Timestamp.fromDate(start),
      move_in_date: Timestamp.fromDate(start), end_date: Timestamp.fromDate(end),
      move_out_date: null, monthly_rent: 10_000, deposit_amount: 0,
      note: 'Synthetic payOS Staging acceptance fixture', created_by: owner.uid,
      created_at: Timestamp.fromDate(now), signed_at: Timestamp.fromDate(now),
      updated_at: Timestamp.fromDate(now),
    });
    tx.create(lockRef, { owner_id: owner.uid, property_id: propertyId,
      room_id: roomId, contract_id: contractId, updated_at: Timestamp.fromDate(now) });
    tx.create(summaryRef, { contract_id: contractId, owner_id: owner.uid,
      unpaid_invoice_count: 0, initialized: true, schema_version: 2,
      updated_at: FieldValue.serverTimestamp() });
  });
  console.log(JSON.stringify({ projectId, propertyId, propertyName: 'TEST PAYOS',
    roomId, roomCode: 'PAYOS-01', contractId, tenantProfileId: profile.id,
    tenantLinked: true, monthlyRentVnd: 10_000, invoiceCreated: false,
    paymentLinkCreated: false }));
}

main().catch((error) => {
  console.error(JSON.stringify({ stagingFixtureCreated: false,
    code: error.code || error.name || 'FIXTURE_FAILED' }));
  process.exitCode = 1;
});
