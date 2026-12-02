'use strict';

const { before, after, test } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { initializeApp, deleteApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { createProfileService } = require('../profile_service');

let app;
let db;
let profiles;

before(() => {
  if (!process.env.FIRESTORE_EMULATOR_HOST || process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
    throw new Error('Tests require the demo-rentflow Firestore emulator.');
  }
  app = initializeApp({ projectId: 'demo-rentflow' }, 'profile-tests');
  db = getFirestore(app);
  profiles = createProfileService(db);
});

after(async () => {
  if (app) await deleteApp(app);
});

function registration(role = 'OWNER') {
  return {
    uid: randomUUID(),
    email: `${randomUUID()}@example.invalid`,
    role,
    fullName: 'Test User',
    phoneNumber: '0900000000',
  };
}

test('owner registration is atomic and retries do not duplicate or overwrite', async () => {
  const input = registration();
  const results = await Promise.all(Array.from({ length: 5 }, () => profiles.register(input)));
  assert.equal(results.filter((result) => result.status === 'created').length, 1);
  assert.equal(results.filter((result) => result.status === 'existing').length, 4);
  const users = await db.collection('Users').where('firebase_uid', '==', input.uid).get();
  assert.equal(users.size, 1);
  const user = users.docs[0];
  assert.notEqual(user.id, input.uid);
  assert.notEqual(user.get('user_id'), user.id);
  assert.equal(user.get('role'), 'OWNER');
  assert.equal(user.get('password'), undefined);
  const mapping = await db.collection('AuthUidMappings').doc(input.uid).get();
  assert.equal(mapping.get('user_document_id'), user.id);
  assert.equal(mapping.get('user_id'), user.get('user_id'));
  assert.ok(mapping.get('created_at'));
  assert.match(mapping.get('registration_request_hash'), /^[a-f0-9]{64}$/);
  assert.equal(await profiles.isCompletedRetry(input), true);
  assert.equal(await profiles.isCompletedRetry({ ...input, fullName: 'Changed' }), false);
  assert.equal(await profiles.isCompletedRetry({ ...input, role: 'TENANT' }), false);
  assert.equal((await profiles.getProfile(input.uid, { emailVerified: true })).access, 'OWNER');
  await assert.rejects(profiles.getProfile(input.uid, { emailVerified: false }), { code: 'failed-precondition' });
  await assert.rejects(profiles.register({ ...input, fullName: 'Changed' }), { code: 'failed-precondition' });
  assert.equal((await user.ref.get()).get('full_name'), input.fullName);
});

test('tenant registration creates one pending tenant linked to Users document ID', async () => {
  const input = registration('TENANT');
  await profiles.register(input);
  const user = (await db.collection('Users').where('firebase_uid', '==', input.uid).get()).docs[0];
  const tenant = await db.collection('Tenants').where('user_id', '==', user.id).get();
  assert.equal(tenant.size, 1);
  assert.notEqual(tenant.docs[0].get('tenant_id'), tenant.docs[0].id);
  assert.equal(tenant.docs[0].get('link_status'), 'PENDING');
  assert.equal((await profiles.getProfile(input.uid, { emailVerified: true })).access, 'TENANT_LINK_PENDING');
  assert.deepEqual(await profiles.register(input), { status: 'existing' });
});

test('competing registration roles cannot create two profiles for one UID', async () => {
  const input = registration();
  const results = await Promise.allSettled([
    profiles.register(input),
    profiles.register({ ...input, role: 'TENANT' }),
  ]);
  assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
  assert.equal(results.filter((result) => result.status === 'rejected' &&
    result.reason.code === 'failed-precondition').length, 1);
  assert.equal((await db.collection('Users').where('firebase_uid', '==', input.uid).get()).size, 1);
});

test('cannot change an existing role or restore incomplete tenant as success', async () => {
  const input = registration();
  await profiles.register(input);
  await assert.rejects(profiles.register({ ...input, role: 'TENANT' }), { code: 'failed-precondition' });

  const tenantInput = registration('TENANT');
  await db.collection('Users').doc().create({
    firebase_uid: tenantInput.uid,
    role: 'TENANT',
    account_status: 'ACTIVE',
  });
  await assert.rejects(profiles.register(tenantInput), { code: 'failed-precondition' });
});

test('duplicate legacy profiles and inconsistent indexes fail closed', async () => {
  const input = registration();
  await Promise.all([
    db.collection('Users').doc().create({ firebase_uid: input.uid }),
    db.collection('Users').doc().create({ firebase_uid: input.uid }),
  ]);
  await assert.rejects(profiles.register(input), { code: 'failed-precondition' });

  const other = registration();
  await db.collection('AuthUidMappings').doc(other.uid).create({ user_document_id: 'missing' });
  await assert.rejects(profiles.register(other), { code: 'failed-precondition' });
});

test('existing legacy user without a mapping is never linked automatically', async () => {
  const input = registration();
  const legacy = db.collection('Users').doc();
  await legacy.create({
    firebase_uid: input.uid,
    user_id: randomUUID(),
    role: 'OWNER',
    account_status: 'ACTIVE',
    full_name: input.fullName,
    email: input.email,
    phone_number: input.phoneNumber,
  });
  const before = (await legacy.get()).data();
  await assert.rejects(profiles.getProfile(input.uid, { emailVerified: true }), { code: 'failed-precondition' });
  await assert.rejects(profiles.register(input), { code: 'failed-precondition' });
  assert.deepEqual((await legacy.get()).data(), before);
  const mapping = await db.collection('AuthUidMappings').doc(input.uid).get();
  assert.equal(mapping.exists, false);
  assert.equal(await profiles.isCompletedRetry(input), false);
});

test('existing email with different UID or casing fails without creating a profile', async () => {
  const input = registration();
  const legacy = db.collection('Users').doc();
  await legacy.create({ firebase_uid: randomUUID(), email: input.email.toUpperCase() });
  await assert.rejects(profiles.register(input), { code: 'already-exists' });
  assert.equal((await db.collection('Users').where('firebase_uid', '==', input.uid).get()).size, 0);
  assert.equal((await db.collection('AuthUidMappings').doc(input.uid).get()).exists, false);
  assert.equal((await legacy.get()).get('email'), input.email.toUpperCase());
});

test('concurrent registrations cannot create two profiles for one email', async () => {
  const first = registration();
  const second = { ...registration('TENANT'), email: first.email.toUpperCase() };
  const results = await Promise.allSettled([profiles.register(first), profiles.register(second)]);
  assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
  assert.equal(results.filter((result) => result.status === 'rejected' &&
    result.reason.code === 'already-exists').length, 1);
  const docs = await db.collection('Users').where('firebase_uid', 'in', [first.uid, second.uid]).get();
  assert.equal(docs.size, 1);
});

test('retry with a missing or different fingerprint is rejected', async () => {
  const input = registration();
  await profiles.register(input);
  const mapping = db.collection('AuthUidMappings').doc(input.uid);
  await mapping.update({ registration_request_hash: 'incorrect' });
  assert.equal(await profiles.isCompletedRetry(input), false);
  await assert.rejects(profiles.register(input), { code: 'failed-precondition' });
});
test('inconsistent tenant or mapping cannot be registered as existing', async () => {
  const input = registration('TENANT');
  await profiles.register(input);
  assert.equal(await profiles.isCompletedRetry(input), true);
  const user = (await db.collection('Users').where('firebase_uid', '==', input.uid).get()).docs[0];
  const tenant = (await db.collection('Tenants').where('user_id', '==', user.id).get()).docs[0];
  await tenant.ref.update({ link_status: 'LINKED' });
  assert.equal(await profiles.isCompletedRetry(input), false);
  await assert.rejects(profiles.register(input), { code: 'failed-precondition' });
  await db.collection('AuthUidMappings').doc(input.uid).update({ user_id: '' });
  await assert.rejects(profiles.isCompletedRetry(input), { code: 'failed-precondition' });
  await assert.rejects(profiles.register(input), { code: 'failed-precondition' });
});

test('disabled, missing and incomplete profiles do not gain access', async () => {
  const uid = randomUUID();
  await assert.rejects(profiles.getProfile(uid, { emailVerified: true }), { code: 'not-found' });
  const input = registration();
  await profiles.register(input);
  const user = (await db.collection('Users').where('firebase_uid', '==', input.uid).get()).docs[0];
  await user.ref.update({ account_status: 'DISABLED' });
  await assert.rejects(profiles.getProfile(input.uid, { emailVerified: true }), { code: 'permission-denied' });

  const managerUid = randomUUID();
  const managerRef = db.collection('Users').doc();
  const managerId = randomUUID();
  await managerRef.create({
    firebase_uid: managerUid,
    user_id: managerId,
    role: 'MANAGER',
    account_status: 'ACTIVE',
  });
  await db.collection('AuthUidMappings').doc(managerUid).create({
    user_document_id: managerRef.id,
    user_id: managerId,
  });
  await assert.rejects(profiles.getProfile(managerUid, { emailVerified: false }), { code: 'failed-precondition' });
  const manager = (await db.collection('Users').where('firebase_uid', '==', managerUid).get()).docs[0];
  await manager.ref.update({ must_change_password: true });
  await assert.rejects(profiles.getProfile(managerUid, { emailVerified: false }), { code: 'failed-precondition' });
  assert.equal((await profiles.getProfile(managerUid, { emailVerified: true })).access, 'PASSWORD_CHANGE_REQUIRED');
  await manager.ref.update({ must_change_password: false });
  assert.equal((await profiles.getProfile(managerUid, { emailVerified: true })).access, 'MANAGER_ASSIGNMENT_REQUIRED');
});

test('registration rejects a missing name or required phone number', async () => {
  const input = registration();
  await assert.rejects(profiles.register({ ...input, fullName: ' ' }), { code: 'invalid-argument' });
  await assert.rejects(profiles.register({ ...input, phoneNumber: ' ' }), { code: 'invalid-argument' });
  await assert.rejects(profiles.register({ ...input, phoneNumber: 'not-a-phone' }), { code: 'invalid-argument' });
  assert.equal((await db.collection('Users').where('firebase_uid', '==', input.uid).get()).size, 0);
});
