'use strict';

// Reports only Staging document IDs for an Owner profile/contract whose
// Tenant account is not linked, for Tenant invitation AppRouter acceptance.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST) throw new Error('Staging-only inspection guard failed.');

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  const owner = await auth.getUserByEmail('owner.rfstg@rentflow.invalid');
  const mapping = await db.doc(`AuthUidMappings/${owner.uid}`).get();
  const userId = mapping.get('user_document_id');
  const ownerUser = typeof userId === 'string' ? await db.doc(`Users/${userId}`).get() : null;
  if (!ownerUser?.exists || ownerUser.get('role') !== 'OWNER' || ownerUser.get('firebase_uid') !== owner.uid) {
    throw new Error('Owner mapping could not be verified.');
  }
  const profiles = await db.collection('Tenants').where('owner_id', '==', owner.uid).get();
  const result = [];
  for (const profile of profiles.docs) {
    if (profile.get('user_id') != null || profile.get('link_status') === 'LINKED') continue;
    const contracts = await db.collection('Contracts').where('tenant_id', '==', profile.id).get();
    for (const contract of contracts.docs) {
      if (contract.get('owner_id') === owner.uid) result.push({
        tenantId: profile.id,
        contractId: contract.id,
        status: contract.get('contract_status') || null,
      });
    }
  }
  process.stdout.write(`${JSON.stringify(result)}\n`);
}
main().catch((error) => { process.stderr.write(`Staging link candidate lookup failed: ${error.message}\n`); process.exitCode = 1; });
