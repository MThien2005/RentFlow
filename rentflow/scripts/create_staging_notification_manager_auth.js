'use strict';

// Creates the temporary Firebase Auth identity used by notification
// acceptance. Before activation, reruns may rotate only this exact, isolated
// test UID's password. Firestore role/scope are still granted by the Owner
// invitation flow and Manager activation repository under Firestore Rules.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
const email = 'manager.notification.rfstg@rentflow.invalid';
const uid = 'rfstg_notification_manager_20261231';
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_LIFECYCLE_FIXTURES !== projectId) {
  throw new Error('Refusing account creation outside explicitly selected Staging.');
}

function readTestEnv() {
  const file = path.resolve('.env.staging.test');
  const stat = fs.statSync(file);
  if ((stat.mode & 0o077) !== 0) throw new Error('Staging test env file must have mode 0600.');
  const values = Object.fromEntries(fs.readFileSync(file, 'utf8').split(/\r?\n/)
    .filter((line) => line && !line.startsWith('#'))
    .map((line) => { const i = line.indexOf('='); return [line.slice(0, i), line.slice(i + 1)]; }));
  if (values.FIREBASE_PROJECT_ID !== projectId) {
    throw new Error('Staging test env file is not scoped to this project.');
  }
  return { file, values };
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  const [byEmail, byUid, profile, assignment, mapping] = await Promise.all([
    auth.getUserByEmail(email).catch((error) => error.code === 'auth/user-not-found' ? null : Promise.reject(error)),
    auth.getUser(uid).catch((error) => error.code === 'auth/user-not-found' ? null : Promise.reject(error)),
    db.doc(`Users/${uid}`).get(),
    db.doc(`ManagerAssignments/${uid}`).get(),
    db.doc(`AuthUidMappings/${uid}`).get(),
  ]);
  if (profile.exists || assignment.exists || mapping.exists ||
      (byEmail && byEmail.uid !== uid) || (byUid && byUid.email !== email)) {
    throw new Error('Notification Manager fixture conflicts with existing account data; refusing changes.');
  }
  const { file, values } = readTestEnv();
  const password = crypto.randomBytes(32).toString('base64url');
  if (byUid) {
    await auth.updateUser(uid, { password, emailVerified: true, disabled: false });
  } else {
    await auth.createUser({ uid, email, password, emailVerified: true,
      displayName: 'Staging Notification Manager' });
  }
  const lines = fs.readFileSync(file, 'utf8').split(/\r?\n/)
    .filter((line) => line && !line.startsWith('STAGING_NOTIFICATION_MANAGER_PASSWORD='));
  lines.push(`STAGING_NOTIFICATION_MANAGER_PASSWORD=${password}`);
  fs.writeFileSync(file, `${lines.join('\n')}\n`, { mode: 0o600 });
  fs.chmodSync(file, 0o600);
  process.stdout.write(JSON.stringify({ created: true, projectId }) + '\n');
}

main().catch((error) => {
  process.stderr.write(`Staging notification Manager Auth setup failed: ${error.message}\n`);
  process.exitCode = 1;
});
