'use strict';

// Deletes only the isolated Manager created for the notification acceptance.
// The account UID/email and every document relation are checked before writes.
const fs = require('node:fs');
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
const managerEmail = 'manager.notification.rfstg@rentflow.invalid';
const managerUid = 'rfstg_notification_manager_20261231';
const requestId = process.env.RENTFLOW_STAGING_MANAGER_NOTICE_REQUEST_ID;
const foreignNotificationId = process.env.RENTFLOW_STAGING_FOREIGN_NOTIFICATION_ID;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_LIFECYCLE_FIXTURES !== projectId ||
    !requestId?.startsWith('rf_lifecycle_manager_notice_') ||
    !foreignNotificationId?.startsWith('rf_notification_owner_')) {
  throw new Error('Refusing cleanup without exact Staging fixture scope.');
}

async function deleteDocs(query) {
  const snapshot = await query.get();
  for (const doc of snapshot.docs) await doc.ref.delete();
  return snapshot.size;
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  const owner = await auth.getUserByEmail('owner.rfstg@rentflow.invalid');
  const oldManager = await auth.getUserByEmail('manager.acceptance.rfstg@rentflow.invalid');
  const oldAssignment = await db.doc(`ManagerAssignments/${oldManager.uid}`).get();
  if (oldAssignment.get('status') !== 'REVOKED') {
    throw new Error('Existing revoked Manager assignment changed; refusing cleanup.');
  }

  const manager = await auth.getUser(managerUid).catch((error) => {
    if (error.code === 'auth/user-not-found') return null;
    throw error;
  });
  if (manager && manager.email !== managerEmail) throw new Error('Test Manager UID/email mismatch.');
  const ownerMapping = await db.doc(`AuthUidMappings/${owner.uid}`).get();
  const ownerUserId = ownerMapping.get('user_document_id');
  if (typeof ownerUserId !== 'string') throw new Error('Staging Owner mapping is missing.');

  const ownerRequests = await db.collection('MaintenanceRequests')
    .where('owner_id', '==', owner.uid).get();
  const fixtureRequests = ownerRequests.docs.filter((doc) =>
    doc.id.startsWith('rf_lifecycle_manager_notice_') &&
    doc.get('title') === 'Lifecycle Staging manager notice fixture');
  if (!fixtureRequests.some((doc) => doc.id === requestId)) {
    throw new Error('The selected Manager notice fixture is missing.');
  }
  const foreignRef = db.doc(`Notifications/${foreignNotificationId}`);
  const foreign = await foreignRef.get();
  if (foreign.exists && (foreign.get('recipient_user_id') !== ownerUserId ||
      foreign.get('recipient_role') !== 'OWNER' ||
      !String(foreign.get('title') || '').startsWith('Staging Owner notice '))) {
    throw new Error('Foreign Owner notification fixture identity mismatch.');
  }

  let deletedInvitations = 0;
  const invitations = await db.collection('ManagerInvitations')
    .where('owner_id', '==', owner.uid).where('email', '==', managerEmail).get();
  for (const invitation of invitations.docs) {
    const data = invitation.data();
    if (!['PENDING', 'USED', 'REVOKED'].includes(data.status) ||
        (data.manager_uid && data.manager_uid !== managerUid)) {
      throw new Error('Invitation is not the isolated test Manager invitation.');
    }
    await deleteDocs(invitation.ref.collection('properties'));
    await invitation.ref.delete();
    deletedInvitations++;
  }

  const assignmentRef = db.doc(`ManagerAssignments/${managerUid}`);
  const assignment = await assignmentRef.get();
  if (assignment.exists && (assignment.get('firebase_uid') !== managerUid ||
      assignment.get('email') !== managerEmail || assignment.get('owner_id') !== owner.uid)) {
    throw new Error('Manager assignment identity mismatch; refusing deletion.');
  }
  await deleteDocs(assignmentRef.collection('properties'));
  if (assignment.exists) await assignmentRef.delete();

  const profileRef = db.doc(`Users/${managerUid}`);
  const profile = await profileRef.get();
  if (profile.exists && (profile.get('firebase_uid') !== managerUid ||
      profile.get('email') !== managerEmail || profile.get('role') !== 'MANAGER')) {
    throw new Error('Manager profile identity mismatch; refusing deletion.');
  }
  if (profile.exists) await profileRef.delete();

  const mappingRef = db.doc(`AuthUidMappings/${managerUid}`);
  const mapping = await mappingRef.get();
  if (mapping.exists && mapping.get('user_document_id') !== managerUid) {
    throw new Error('Manager UID mapping points to another profile.');
  }
  if (mapping.exists) await mappingRef.delete();
  const reservationRef = db.doc(`AuthEmailReservations/${managerEmail}`);
  const reservation = await reservationRef.get();
  if (reservation.exists && reservation.get('firebase_uid') !== managerUid) {
    throw new Error('Email reservation belongs to another account.');
  }
  if (reservation.exists) await reservationRef.delete();

  const readsRef = db.doc(`ManagerNotificationReads/${managerUid}`);
  await deleteDocs(readsRef.collection('items'));
  await readsRef.delete().catch((error) => {
    if (error.code !== 5) throw error;
  });
  await deleteDocs(db.collection('Notifications').where('recipient_manager_id', '==', managerUid));
  for (const fixtureRequest of fixtureRequests) await fixtureRequest.ref.delete();
  if (foreign.exists) await foreignRef.delete();
  if (manager) await auth.deleteUser(managerUid);

  for (const docPath of [
    `Users/${managerUid}`, `AuthUidMappings/${managerUid}`,
    `ManagerAssignments/${managerUid}`, `ManagerNotificationReads/${managerUid}`,
    `AuthEmailReservations/${managerEmail}`,
    `Notifications/${foreignNotificationId}`,
  ]) {
    if ((await db.doc(docPath).get()).exists) throw new Error('Cleanup verification found a remaining fixture document.');
  }
  for (const fixtureRequest of fixtureRequests) {
    if ((await fixtureRequest.ref.get()).exists) throw new Error('A Manager notification fixture remains after cleanup.');
  }
  if (await auth.getUser(managerUid).then(() => true).catch((error) => {
    if (error.code === 'auth/user-not-found') return false;
    throw error;
  })) throw new Error('Test Manager Auth account remains after cleanup.');
  const oldAssignmentAfter = await db.doc(`ManagerAssignments/${oldManager.uid}`).get();
  if (oldAssignmentAfter.get('status') !== 'REVOKED') throw new Error('Old revoked Manager assignment changed.');

  const envPath = path.resolve('.env.staging.test');
  const envStat = fs.statSync(envPath);
  if ((envStat.mode & 0o077) !== 0) throw new Error('Staging test env file permissions are not private.');
  const cleanedEnv = fs.readFileSync(envPath, 'utf8')
    .split(/\r?\n/).filter((line) => !line.startsWith('STAGING_NOTIFICATION_MANAGER_PASSWORD='))
    .join('\n').replace(/\n*$/, '\n');
  fs.writeFileSync(envPath, cleanedEnv, { mode: 0o600 });
  fs.chmodSync(envPath, 0o600);
  process.stdout.write(JSON.stringify({
    cleaned: true, projectId, invitationsRemoved: deletedInvitations,
    managerAuthRemoved: Boolean(manager), managerFixtureRemoved: true,
    oldRevokedAssignmentPreserved: true,
  }) + '\n');
}

main().catch((error) => {
  process.stderr.write(`Staging notification Manager cleanup failed: ${error.message}\n`);
  process.exitCode = 1;
});
