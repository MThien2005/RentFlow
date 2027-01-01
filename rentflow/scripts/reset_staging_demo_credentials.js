'use strict';

// Reset only the explicitly approved Staging demo accounts, preserving each
// Firebase UID and all RentFlow business documents. Password values are read
// from the local 0600 Staging env file and never printed.
const fs = require('node:fs');
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { applicationDefault, getApps, initializeApp } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
const envPath = path.resolve('.env.staging.test');
const envText = fs.readFileSync(envPath, 'utf8');
const env = Object.fromEntries(envText.split(/\r?\n/).filter(Boolean).map((line) => {
  const separator = line.indexOf('=');
  return [line.slice(0, separator), line.slice(separator + 1)];
}));
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    env.FIREBASE_PROJECT_ID !== projectId ||
    process.env.RENTFLOW_RESET_STAGING_DEMO_CREDENTIALS !== projectId ||
    typeof env.STAGING_TEST_PASSWORD !== 'string' || env.STAGING_TEST_PASSWORD.length < 6) {
  throw new Error('Refusing password reset: explicit Staging project guard failed.');
}

const accounts = [
  { role: 'owner', businessRole: 'OWNER', email: 'owner.rfstg@rentflow.invalid', uid: 'YNNawrPtISdXrtgzPdlSe6Qebs23' },
  { role: 'manager', businessRole: 'MANAGER', email: 'manager.acceptance.rfstg@rentflow.invalid', uid: 'rfstg_acceptance_manager_01' },
  { role: 'tenant-old', businessRole: 'TENANT', email: 'tenant.rfstg@rentflow.invalid', uid: 'ZyV8308C3gbxP4mnAlC47Vn96SB3' },
  { role: 'tenant-replacement', businessRole: 'TENANT', email: 'tenant.replacement.rfstg@rentflow.invalid', uid: 'rfstg_acceptance_replacement_01' },
];

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Firebase project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  for (const account of accounts) {
    const current = await auth.getUserByEmail(account.email);
    const mapping = await db.doc(`AuthUidMappings/${current.uid}`).get();
    const businessId = mapping.get('user_document_id') || mapping.get('user_id');
    const user = typeof businessId === 'string'
      ? await db.doc(`Users/${businessId}`).get()
      : null;
    if (current.uid !== account.uid || current.disabled || !mapping.exists ||
        !user?.exists || user.get('role') !== account.businessRole ||
        user.get('account_status') !== 'ACTIVE') {
      throw new Error(`Refusing reset: the existing ${account.role} identity or mapping changed.`);
    }
    await auth.updateUser(current.uid, { password: env.STAGING_TEST_PASSWORD });
  }
  process.stdout.write(JSON.stringify({
    projectId,
    resetAccounts: accounts.map(({ role, email, uid }) => ({ role, email, uid })),
    passwordSource: '.env.staging.test (not printed)',
    businessDocumentsChanged: false,
  }) + '\n');
}

main().catch((error) => {
  process.stderr.write(`Staging credential reset failed: ${error.message}\n`);
  process.exitCode = 1;
});
